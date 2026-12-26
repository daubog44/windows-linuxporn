fn main() {
    println!("cargo:rerun-if-changed=assets/orbit.ico");
    // icona 1: GPUI la usa anche per la finestra
    embed_resource::compile("assets/orbit.rc", [format!("VER=\"{}\"", std::env::var("CARGO_PKG_VERSION").unwrap())]).manifest_optional().unwrap();
}
