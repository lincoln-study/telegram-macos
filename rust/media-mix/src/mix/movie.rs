use super::{CACHED_FILTERS, Track};
use std::ops::Range;

const TICKS: f64 = 705_600_000.0;
const LIMIT: i64 = 100_000_000 * 705_600_000;
const BLOCK: usize = 8192;

pub struct Clip<'a> {
    pub track: &'a Track,
    pub span: Range<i64>,
    pub source: i64,
    pub volume: f32,
}

pub struct MovieBlock {
    pub start: usize,
    pub frames: usize,
    pub rate: u32,
    pub channels: usize,
}

struct Window {
    input: Range<i64>,
    output: Range<usize>,
    offset: f64,
}

impl MovieBlock {
    fn valid(&self) -> bool {
        (1..=BLOCK).contains(&self.frames)
            && (1..=2).contains(&self.channels)
            && (4000..=192000).contains(&self.rate)
            && self.start.checked_add(self.frames).is_some()
    }

    fn position(&self, tick: i64) -> i64 {
        (tick as f64 / TICKS * f64::from(self.rate) + 0.000_01).round() as i64
    }

    fn window(&self, clip: &Clip<'_>) -> Option<Window> {
        let track = clip.track;
        if track.output != self.rate
            || track.channels != self.channels
            || clip.span.start > clip.span.end
            || [clip.span.start, clip.span.end, clip.source].iter().any(|t| !(-LIMIT..=LIMIT).contains(t))
        {
            return None;
        }
        let origin = self.position(clip.span.start);
        let start = (origin.max(0) as usize).max(self.start);
        let end = (self.position(clip.span.end).max(0) as usize).min(self.start + self.frames);
        if clip.volume == 0.0 || start >= end {
            return Some(Window { input: 0..0, output: 0..0, offset: 0.0 });
        }
        self.selected(track, clip.source, clip.span.start, start..end)
    }

    fn selected(&self, track: &Track, source: i64, tick: i64, frames: Range<usize>) -> Option<Window> {
        let Range { start, end } = frames;
        let output = (start - self.start) * self.channels..(end - self.start) * self.channels;
        let rate = f64::from(track.input);
        if track.half == 0 {
            let source_frame = ((source as f64 / TICKS) * rate + 0.000_01).floor() as i64;
            let first = source_frame.checked_add(i64::try_from(start).ok()?)?.checked_sub(self.position(tick))?;
            let last = first.checked_add(i64::try_from(end - start).ok()?)?;
            return Some(Window { input: first..last, output, offset: 0.0 });
        }
        let offset = source.checked_sub(tick)? as f64 / TICKS * rate;
        let center = |i: usize| ((i as f64) * track.step + offset).max(0.0) as i64;
        let half = track.half as i64;
        let first = center(start).checked_sub(half - 1)?;
        let last = center(end - 1).checked_add(half + 1)?;
        Some(Window { input: first..last, output, offset })
    }

    pub fn input(&self, clip: &Clip<'_>) -> Option<Range<i64>> {
        if !self.valid() {
            return None;
        }
        Some(self.window(clip)?.input)
    }

    pub fn write(&self, clips: &[(Clip<'_>, &[f32])], output: &mut [u8]) -> Option<()> {
        if !self.valid() || output.len() != self.frames * self.channels * 2 {
            return None;
        }
        let mut mixed = vec![0.0; self.frames * self.channels];
        for (clip, samples) in clips {
            let win = self.window(clip)?;
            if win.output.is_empty() {
                continue;
            }
            win.add(self, clip.track, samples, clip.volume, &mut mixed)?;
        }
        for (pair, v) in output.as_chunks_mut::<2>().0.iter_mut().zip(mixed) {
            let value = (v * 32768.0).round().min(32767.0) as i16;
            *pair = value.to_le_bytes();
        }
        Some(())
    }
}

impl Window {
    fn sample_count(&self, track: &Track) -> usize {
        (self.input.end - self.input.start) as usize * track.source
    }

    fn add(&self, block: &MovieBlock, track: &Track, samples: &[f32], volume: f32, mixed: &mut [f32]) -> Option<()> {
        if samples.len() != self.sample_count(track) {
            return None;
        }
        let start = block.start + self.output.start / block.channels;
        let first = if track.half == 0 { start as i64 } else { self.input.start };
        track.add(samples, first, start, self.offset, volume, &mut mixed[self.output.clone()]).then_some(())
    }
}

#[derive(Default)]
pub struct MovieMixer {
    block: Option<MovieBlock>,
    tracks: Vec<Track>,
    pending: Option<(usize, Window, f32)>,
    mixed: Vec<f32>,
    scratch: Vec<f32>,
}

impl MovieMixer {
    pub fn reset(&mut self, block: MovieBlock) -> Option<()> {
        self.block = None;
        self.pending = None;
        let count = block.frames.checked_mul(block.channels)?;
        if !(1..=2).contains(&block.channels)
            || !(1..=64 * 1024 * 1024).contains(&count)
            || block.start.checked_add(block.frames)? as f64 > super::FARTHEST
        {
            return None;
        }
        self.mixed.clear();
        self.mixed.resize(count, 0.0);
        self.block = Some(block);
        Some(())
    }

    pub fn prepare(
        &mut self,
        rate: u32,
        channels: usize,
        source: i64,
        tick: i64,
        frames: Range<usize>,
        volume: f32,
    ) -> Option<Range<i64>> {
        let block = self.block.take()?;
        if self.pending.is_some()
            || frames.is_empty()
            || frames.start < block.start
            || frames.end > block.start + block.frames
        {
            return None;
        }
        let index = match self
            .tracks
            .iter()
            .position(|t| (t.input, t.output, t.source, t.channels) == (rate, block.rate, channels, block.channels))
        {
            Some(index) => index,
            None => {
                let track = Track::new(rate, block.rate, channels, block.channels)?;
                if self.tracks.len() == CACHED_FILTERS {
                    self.tracks.remove(0);
                }
                self.tracks.push(track);
                self.tracks.len() - 1
            }
        };
        let window = block.selected(&self.tracks[index], source, tick, frames)?;
        let input = window.input.clone();
        self.pending = Some((index, window, volume));
        self.block = Some(block);
        Some(input)
    }

    pub fn add(&mut self, samples: &[[u8; 4]]) -> Option<()> {
        let block = self.block.take()?;
        let (index, window, volume) = self.pending.take()?;
        let track = &self.tracks[index];
        if samples.len() != window.sample_count(track) {
            return None;
        }
        let values = samples.iter().map(|raw| f32::from_le_bytes(*raw));
        if track.half == 0 && track.source == track.channels {
            if volume != 0.0 {
                Track::scale_into(values, volume, &mut self.mixed[window.output]);
            }
        } else {
            self.scratch.clear();
            self.scratch.extend(values);
            window.add(&block, track, &self.scratch, volume, &mut self.mixed)?;
        }
        self.block = Some(block);
        Some(())
    }

    pub fn take(&mut self, output: &mut [[u8; 4]]) -> Option<()> {
        self.block.take()?;
        if self.pending.is_some() || output.len() != self.mixed.len() {
            return None;
        }
        for (dst, sample) in output.iter_mut().zip(&self.mixed) {
            *dst = sample.to_le_bytes();
        }
        Some(())
    }
}
