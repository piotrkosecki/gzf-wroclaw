use naga::{back::wgsl, front::glsl, valid::*};
fn main() {
    let path = std::env::args().nth(1).unwrap();
    let code = std::fs::read_to_string(path).unwrap();
    let mut front = glsl::Frontend::default();
    let module = front
        .parse(&glsl::Options::from(naga::ShaderStage::Fragment), &code)
        .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&code)));
    let info = Validator::new(ValidationFlags::all(), Capabilities::all())
        .validate(&module)
        .unwrap_or_else(|e| panic!("{}", e.emit_to_string(&code)));
    let source = wgsl::write_string(&module, &info, wgsl::WriterFlags::empty()).unwrap();
    print!("{source}");
}
