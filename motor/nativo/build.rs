use std::env;
use std::process::Command;

/// En Android x86_64 (el emulador), LAME pregunta qué sabe hacer el procesador con `__cpu_model`, que está en
/// una biblioteca de clang que Rust no enlaza por su cuenta.
fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    if env::var("TARGET").as_deref() != Ok("x86_64-linux-android") {
        return;
    }
    let mut clang: Command = cc::Build::new().get_compiler().to_command();
    let sale = clang.args(["--rtlib=compiler-rt", "--print-libgcc-file-name"]).output().expect("falta el clang del NDK");
    let biblioteca = String::from_utf8(sale.stdout).expect("la ruta no es texto");
    println!("cargo:rustc-link-arg-cdylib={}", biblioteca.trim());
}
