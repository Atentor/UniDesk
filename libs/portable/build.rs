#[cfg(windows)]
fn main() -> Result<(), Box<dyn std::error::Error>> {
    use std::{env, io, path::PathBuf, process::Command};

    let script = "../../scripts/windows_brand.py";
    for input in [
        script,
        "../../branding/config.toml",
        "../../Cargo.toml",
        "../../flutter/pubspec.yaml",
        "../../flutter/windows/runner/Runner.rc",
        "../../flutter/windows/runner/resource.h",
        "../../res/icon.ico",
        "../../res/manifest.xml",
    ] {
        println!("cargo:rerun-if-changed={input}");
    }
    println!("cargo:rerun-if-env-changed=UNIDESK_PYTHON");
    let output = PathBuf::from(env::var("OUT_DIR")?).join("portable.rc");
    let python = env::var_os("UNIDESK_PYTHON").unwrap_or_else(|| "python".into());
    let status = Command::new(python)
        .arg(script)
        .arg(&output)
        .args(["--portable", "--target", "UniDesk-Portable.exe"])
        .status()?;
    if !status.success() {
        return Err(io::Error::other("Falha ao gerar os recursos da versão portátil").into());
    }
    winres::WindowsResource::new()
        .add_toolkit_include(true)
        .set_resource_file(&output.to_string_lossy())
        .compile()?;
    Ok(())
}

#[cfg(not(windows))]
fn main() {}
