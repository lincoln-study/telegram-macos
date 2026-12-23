# Paths of the built libraries, in the form the manifest needs on each system.
here() { if command -v cygpath > /dev/null; then cygpath -m "$PWD/$1"; else echo "$PWD/$1"; fi; }
export CLIENT_NATIVE_LIBRARY=$(here native/target/release)
export LOOM_HOST_LIBRARY=$(here host/gpui/target/release)
export CLIENT_MEDIA_LIBRARY=$(here host/media/target/release)
export CLIENT_PLAYBACK_LIBRARY=$(here playback/target/release)
