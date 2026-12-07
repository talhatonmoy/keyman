use std::{env, fs, path::PathBuf};

fn main() {
    // Embed the stamped build identifier (scripts/build-identifier.sh) so the
    // running app can report it; the same file is bundled as a resource by
    // tauri.conf.json so packaged builds carry it in their bundle metadata.
    let manifest_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
    let id_path = manifest_dir.join("BuildIdentifier");
    if let Ok(id) = fs::read_to_string(&id_path) {
        println!("cargo:rustc-env=KEYMAN_BUILD_ID={}", id.trim());
        println!("cargo:rerun-if-changed={}", id_path.display());
    }
    tauri_build::build();
}
