use loom_bridge::{LoomBridgeAnswer, find, keep};
use std::sync::Mutex;
use telegram_media_mix::{MovieBlock, MovieMixer, Resampler, Size, Transform, place_into};

type KeptResampler = Mutex<(Option<Resampler>, Vec<[f32; 2]>)>;

type KeptMix = Mutex<MovieMixer>;

struct PlaceRequest {
    src: Size,
    dst: Size,
    transform: Transform,
}

fn u32s<const N: usize>(input: &[u8]) -> Option<[u32; N]> {
    if input.len() != N * 4 {
        return None;
    }
    let chunks = input.as_chunks::<4>().0;
    Some(std::array::from_fn(|i| u32::from_le_bytes(chunks[i])))
}

fn u64s<const N: usize>(input: &[u8]) -> Option<[u64; N]> {
    if input.len() != N * 8 {
        return None;
    }
    let chunks = input.as_chunks::<8>().0;
    Some(std::array::from_fn(|i| u64::from_le_bytes(chunks[i])))
}

fn resample_open(id: u64, input: &[u8]) -> LoomBridgeAnswer {
    keep(|_| 0, || {
        if id != 0 {
            if !input.is_empty() {
                return None;
            }
            let kept = find::<KeptResampler>(id)?;
            let guard = kept.lock().ok()?;
            return Some(Mutex::new((guard.0.clone(), Vec::<[f32; 2]>::new())));
        }
        let [input_rate, output_rate] = u32s::<2>(input)?;
        Some(Mutex::new((Some(Resampler::new(input_rate, output_rate)?), Vec::<[f32; 2]>::new())))
    })
}

fn resample_write(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    let Ok(place) = <&mut [u8; 8]>::try_from(output) else {
        return false;
    };
    let (frames, []) = input.as_chunks::<8>() else {
        return false;
    };
    let Some(kept) = find::<KeptResampler>(id) else {
        return false;
    };
    let Ok(mut guard) = kept.lock() else {
        return false;
    };
    let (resampler, pending) = &mut *guard;
    let Some(resampler) = resampler.as_mut() else {
        return false;
    };
    pending.clear();
    let mut chunk = [[0.0f32; 2]; 256];
    for group in frames.chunks(256) {
        for (slot, raw) in chunk.iter_mut().zip(group) {
            *slot = [
                f32::from_le_bytes([raw[0], raw[1], raw[2], raw[3]]),
                f32::from_le_bytes([raw[4], raw[5], raw[6], raw[7]]),
            ];
        }
        resampler.write(&chunk[..group.len()], pending);
    }
    *place = (pending.len() as u64).to_le_bytes();
    true
}

fn resample_finish(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    if !input.is_empty() {
        return false;
    }
    let Ok(place) = <&mut [u8; 8]>::try_from(output) else {
        return false;
    };
    let Some(kept) = find::<KeptResampler>(id) else {
        return false;
    };
    let Ok(mut guard) = kept.lock() else {
        return false;
    };
    let (resampler, pending) = &mut *guard;
    pending.clear();
    if let Some(resampler) = resampler.take() {
        resampler.finish(pending);
    }
    *place = (pending.len() as u64).to_le_bytes();
    true
}

fn resample_read(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    if !input.is_empty() {
        return false;
    }
    let Some(kept) = find::<KeptResampler>(id) else {
        return false;
    };
    let Ok(mut guard) = kept.lock() else {
        return false;
    };
    let pending = &mut guard.1;
    let (slots, []) = output.as_chunks_mut::<8>() else {
        return false;
    };
    if slots.len() != pending.len() {
        return false;
    }
    for (dst, &[left, right]) in slots.iter_mut().zip(pending.iter()) {
        dst[..4].copy_from_slice(&left.to_le_bytes());
        dst[4..].copy_from_slice(&right.to_le_bytes());
    }
    pending.clear();
    true
}

fn buffer_open(id: u64, input: &[u8]) -> LoomBridgeAnswer {
    keep(
        |_| 0,
        || (id == 0 && input.is_empty()).then(KeptMix::default),
    )
}

fn with_mix(id: u64, run: impl FnOnce(&mut MovieMixer) -> Option<()>) -> bool {
    let Some(kept) = find::<KeptMix>(id) else {
        return false;
    };
    let Ok(mut mix) = kept.lock() else {
        return false;
    };
    if run(&mut mix).is_none() {
        *mix = MovieMixer::default();
        return false;
    }
    true
}

fn mix_reset(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    with_mix(id, |mix| {
        let [ok] = output else { return None };
        let [start, frames, rate, channels] = u64s(input)?;
        mix.reset(MovieBlock {
            start: start.try_into().ok()?,
            frames: frames.try_into().ok()?,
            rate: rate.try_into().ok()?,
            channels: channels.try_into().ok()?,
        })?;
        *ok = 1;
        Some(())
    })
}

fn mix_prepare(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    with_mix(id, |mix| {
        let ([low, high], []) = output.as_chunks_mut::<8>() else {
            return None;
        };
        let [rate, channels, source, tick, start, end, volume] = u64s(input)?;
        let range = mix.prepare(
            rate.try_into().ok()?,
            channels.try_into().ok()?,
            source as i64,
            tick as i64,
            start.try_into().ok()?..end.try_into().ok()?,
            f32::from_bits(volume.try_into().ok()?),
        )?;
        *low = range.start.to_le_bytes();
        *high = range.end.to_le_bytes();
        Some(())
    })
}

fn mix_add(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    with_mix(id, |mix| {
        let [ok] = output else { return None };
        let (samples, []) = input.as_chunks::<4>() else {
            return None;
        };
        mix.add(samples)?;
        *ok = 1;
        Some(())
    })
}

fn mix_take(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    with_mix(id, |mix| {
        let (slots, []) = output.as_chunks_mut::<4>() else {
            return None;
        };
        if !input.is_empty() {
            return None;
        }
        mix.take(slots)
    })
}

fn place_open(id: u64, input: &[u8]) -> LoomBridgeAnswer {
    keep(|_| 0, || {
        if id != 0 {
            return None;
        }
        let [sw, sh, dw, dh, m11, m12, m21, m22, tx, ty] = u64s::<10>(input)?;
        let src = Size { width: usize::try_from(sw).ok()?, height: usize::try_from(sh).ok()? };
        let dst = Size { width: usize::try_from(dw).ok()?, height: usize::try_from(dh).ok()? };
        let transform = Transform {
            matrix: [f64::from_bits(m11), f64::from_bits(m12), f64::from_bits(m21), f64::from_bits(m22)],
            translation: [f64::from_bits(tx), f64::from_bits(ty)],
        };
        Some(PlaceRequest { src, dst, transform })
    })
}

fn place_run(id: u64, input: &[u8], output: &mut [u8]) -> bool {
    let Some(req) = find::<PlaceRequest>(id) else {
        return false;
    };
    place_into(input, req.src, req.dst, req.transform, output)
}

loom_bridge::border! {
    answer telegram_media_mix_resample_open = resample_open;
    answer telegram_media_mix_buffer_open = buffer_open;
    answer telegram_media_mix_place_open = place_open;
}

loom_bridge::border! {
    fill telegram_media_mix_resample_write = resample_write;
    fill telegram_media_mix_resample_finish = resample_finish;
    fill telegram_media_mix_resample_read = resample_read;
    fill telegram_media_mix_reset = mix_reset;
    fill telegram_media_mix_prepare = mix_prepare;
    fill telegram_media_mix_add = mix_add;
    fill telegram_media_mix_take = mix_take;
    fill telegram_media_mix_place_run = place_run;
}

#[cfg(test)]
mod tests {
    use super::*;

    fn id(answer: LoomBridgeAnswer) -> Option<u64> {
        let text = format!("{answer:?}");
        let id = text.split(['{', ':', ',']).nth(2)?.trim().parse().ok();
        id.filter(|_| answer.state == 0)
    }

    #[test]
    fn media_mix_border_validates_inputs_and_runs() {
        let bad_rate: [u8; 8] = [0; 8];
        assert!(id(resample_open(0, &bad_rate)).is_none());
        let rates: Vec<u8> = [44100u32, 48000].into_iter().flat_map(u32::to_le_bytes).collect();
        let resampler = id(resample_open(0, &rates)).unwrap();
        let mut count_out = [0u8; 8];
        assert!(!resample_write(resampler, &[0u8; 7], &mut count_out));
        let input: Vec<u8> = (0..100).flat_map(|_| [0.5f32.to_le_bytes(), (-0.5f32).to_le_bytes()].concat()).collect();
        assert!(resample_write(resampler, &input, &mut count_out));
        let count = u64::from_le_bytes(count_out) as usize;
        let mut pcm = vec![0u8; count * 8];
        assert!(resample_read(resampler, &[], &mut pcm));
        assert!(resample_finish(resampler, &[], &mut count_out));

        let buf = id(buffer_open(0, &[])).unwrap();
        let mut ok = [0u8; 1];
        assert!(mix_reset(buf, &words([0, 8, 48000, 2]), &mut ok));
        let mut range = [0; 16];
        let prep = words([44100, 2, 0, 0, 0, 8, u64::from(0.5f32.to_bits())]);
        assert!(mix_prepare(buf, &prep, &mut range));
        assert_eq!(range.as_slice(), words([(-15i64) as u64, 23]));
        assert!(mix_add(buf, &[0; 38 * 8], &mut ok));
        let mut mixed = [1u8; 64];
        assert!(mix_take(buf, &[], &mut mixed));
        assert_eq!(mixed, [0; 64]);

        let req_args: Vec<u8> = [
            4u64,
            4,
            2,
            2,
            0.5f64.to_bits(),
            0.0f64.to_bits(),
            0.0f64.to_bits(),
            0.5f64.to_bits(),
            0.0f64.to_bits(),
            0.0f64.to_bits(),
        ]
        .into_iter()
        .flat_map(u64::to_le_bytes)
        .collect();
        let req = id(place_open(0, &req_args)).unwrap();
        let src = vec![128u8; 4 * 4 + 2 * 2 * 2];
        let mut dst = vec![0u8; 2 * 2 + 1 * 1 * 2];
        assert!(place_run(req, &src, &mut dst));
        assert!(!place_run(req, &src[..4], &mut dst));
    }

    fn words<const N: usize>(values: [u64; N]) -> Vec<u8> {
        values.into_iter().flat_map(u64::to_le_bytes).collect()
    }

    #[test]
    fn mix_uses_the_selected_frames_and_rejects_stale_samples() {
        let buf = id(buffer_open(0, &[])).unwrap();
        let mut ok = [0];
        let reset = words([5, 4, 48000, 2]);
        let request = words([
            48000,
            1,
            14700,
            4 * 14700,
            6,
            8,
            u64::from(0.5f32.to_bits()),
        ]);
        let mut bounds = [0; 16];
        let input: Vec<_> = [0.25f32, -0.5]
            .into_iter()
            .flat_map(f32::to_le_bytes)
            .collect();
        let mut output = [7; 32];
        assert!(!mix_prepare(buf, &request, &mut bounds));
        for broken in [&input[..3], &input[..4], &input[..0]] {
            assert!(mix_reset(buf, &reset, &mut ok));
            assert!(mix_prepare(buf, &request, &mut bounds));
            assert_eq!(bounds.as_slice(), words([3, 5]));
            assert!(!mix_add(buf, broken, &mut ok));
            assert!(!mix_add(buf, &input, &mut ok));
            assert!(!mix_take(buf, &[], &mut output));
            assert_eq!(output, [7; 32]);
        }
        assert!(mix_reset(buf, &reset, &mut ok));
        assert!(mix_prepare(buf, &request, &mut bounds));
        assert!(mix_reset(buf, &reset, &mut ok));
        assert!(!mix_add(buf, &input, &mut ok));
        assert!(mix_reset(buf, &reset, &mut ok));
        assert!(mix_prepare(buf, &request, &mut bounds));
        assert!(mix_add(buf, &input, &mut ok));
        assert!(mix_take(buf, &[], &mut output));
        assert_eq!(
            output
                .as_chunks::<4>()
                .0
                .iter()
                .map(|x| f32::from_le_bytes(*x))
                .collect::<Vec<_>>(),
            [0.0, 0.0, 0.125, 0.125, -0.25, -0.25, 0.0, 0.0]
        );
        assert!(!mix_take(buf, &[], &mut output));
    }

    #[test]
    fn mix_changes_format_and_discards_an_incomplete_block() {
        let buf = id(buffer_open(0, &[])).unwrap();
        let mut ok = [0];
        let mut bounds = [0; 16];
        let mut output = [7; 8];
        let reset = words([0, 1, 48000, 2]);
        let request = |channels| words([48000, channels, 0, 0, 0, 1, u64::from(0.5f32.to_bits())]);
        let stereo = [0.5f32.to_le_bytes(), (-1.0f32).to_le_bytes()].concat();
        for bad in [
            request(3),
            words([3999, 2, 0, 0, 0, 1, 0]),
            words([48000, 2, 0, 0, 0, 2, 0]),
        ] {
            assert!(mix_reset(buf, &reset, &mut ok));
            assert!(mix_prepare(buf, &request(2), &mut bounds));
            assert!(mix_add(buf, &stereo, &mut ok));
            assert!(!mix_prepare(buf, &bad, &mut bounds));
            assert!(!mix_take(buf, &[], &mut output));
            assert_eq!(output, [7; 8]);
        }
        assert!(mix_reset(buf, &reset, &mut ok));
        assert!(mix_prepare(buf, &request(2), &mut bounds));
        assert!(mix_add(buf, &stereo, &mut ok));
        assert!(mix_prepare(buf, &request(1), &mut bounds));
        assert!(mix_add(buf, &0.25f32.to_le_bytes(), &mut ok));
        assert!(mix_take(buf, &[], &mut output));
        assert_eq!(
            output,
            [0.375f32.to_le_bytes(), (-0.375f32).to_le_bytes()]
                .concat()
                .as_slice()
        );
        assert!(mix_reset(buf, &reset, &mut ok));
        assert!(mix_take(buf, &[], &mut output));
        assert_eq!(output, [0; 8]);
    }

    #[test]
    fn mix_reads_a_clip_shifted_past_the_edit_limit() {
        let buf = id(buffer_open(0, &[])).unwrap();
        let second = 705_600_000;
        let limit = 100_000_000;
        let gain = u64::from(1.0f32.to_bits());
        let mut ok = [0];
        let mut bounds = [0; 16];
        let mut start = limit * 48000;
        for i in 0..6 {
            let frame = i * 8000;
            let block = words([start, 8000, 48000, 1]);
            let clip = words([48000, 1, 0, limit * second, start, start + 8000, gain]);
            assert!(mix_reset(buf, &block, &mut ok));
            assert!(mix_prepare(buf, &clip, &mut bounds));
            assert_eq!(bounds.as_slice(), words([frame, frame + 8000]));
            assert!(mix_add(buf, &[0; 32000], &mut ok));
            assert!(mix_take(buf, &[], &mut [0; 32000]));
            start += 8000;
        }
        let block = words([start, 1, 48000, 1]);
        let tick = (limit + 1) * second;
        let clip = |rate, source, tick| words([rate, 1, source, tick, start, start + 1, gain]);
        assert!(mix_reset(buf, &block, &mut ok));
        assert!(mix_prepare(buf, &clip(48000, 0, tick), &mut bounds));
        assert_eq!(bounds.as_slice(), words([0, 1]));
        let first = (-2023.0f32 / 2048.0).to_le_bytes();
        assert!(mix_add(buf, &first, &mut ok));
        let mut output = [0; 4];
        assert!(mix_take(buf, &[], &mut output));
        assert_eq!(output, first);

        assert!(mix_reset(buf, &block, &mut ok));
        assert!(mix_prepare(buf, &clip(44100, 0, tick), &mut bounds));
        assert_eq!(bounds.as_slice(), words([(-15i64) as u64, 17]));
        assert!(mix_add(buf, &[0; 32 * 4], &mut ok));
        assert!(mix_take(buf, &[], &mut output));
        assert_eq!(output, [0; 4]);

        assert!(mix_reset(buf, &block, &mut ok));
        let overflow = clip(44100, i64::MIN as u64, tick);
        assert!(!mix_prepare(buf, &overflow, &mut bounds));
        assert!(!mix_take(buf, &[], &mut output));
    }
}
