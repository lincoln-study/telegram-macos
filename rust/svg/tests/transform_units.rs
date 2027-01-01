use telegram_svg::color::ColorPicture;

fn painted(attributes: &str) -> Vec<u8> {
    let source = format!("<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64'><rect {attributes}/></svg>");
    ColorPicture::read(source.into_bytes()).unwrap().image(1.0).unwrap().pixels
}

fn transformed(style: &str) -> Vec<u8> {
    painted(&format!("x='8' y='12' width='12' height='6' style='{style}'"))
}

#[test]
fn css_angles_turn_an_icon_around_its_origin() {
    let expected = painted("x='34' y='10' width='6' height='12'");
    for angle in ["90deg", ".25turn", "100grad", "1.57079633rad"] {
        let style = format!("transform-origin:24px 24px;transform:translate(4px,2px) rotate({angle})");
        assert!(transformed(&style) == expected, "{angle}");
    }
}

#[test]
fn percentage_scales_keep_the_icon_in_view() {
    let expected = painted("x='8' y='24' width='6' height='9'");
    for scale in ["scale(.5,1.5)", "scale(50%,150%)", "scaleX(50%) scaleY(150%)"] {
        let style = format!("transform:translate(4px,6px) {scale}");
        assert!(transformed(&style) == expected, "{scale}");
    }
}

#[test]
fn absolute_lengths_translate_the_scaled_icon() {
    let expected = painted("x='28' y='24' width='18' height='6'");
    for offset in ["translate(16px,12px)", "translate(12pt,.125in)", "translateX(1pc) translateY(9pt)"] {
        let style = format!("transform:{offset} scale(1.5,1)");
        assert!(transformed(&style) == expected, "{offset}");
    }
}
