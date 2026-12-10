use super::{CameraOffset, SvgSurface, SvgView, Vector, invalid, player_frame, svg_geometry};
use cubegin_puzzle::{FACES, PuzzleError, sticker_geometry};
use serde_json::json;
use std::collections::HashMap;

struct Diagram<'a> {
    facelets: &'a [u8],
    focus: Option<&'a [usize]>,
}

impl Diagram<'_> {
    fn color(&self, index: usize) -> &'static str {
        if self.focus.is_some_and(|focus| !focus.contains(&index)) {
            return "#aeb7c4";
        }
        match self.facelets[index] {
            b'U' => "#ffce36",
            b'R' => "#ef4350",
            b'F' => "#23b276",
            b'D' => "#f8fafc",
            b'L' => "#ff922d",
            b'B' => "#397ce4",
            _ => unreachable!("validated facelet color"),
        }
    }

    fn foldouts(&self, view: &SvgView) -> String {
        let Some(focus) = self.focus else {
            return String::new();
        };
        // The left and back rows fold into the top plane, and the bottom row
        // folds into the plane at the foot of the front face.
        let rows = [
            (
                [36, 37, 38],
                [-1.54, 1.5, -1.5],
                [0., 0., 1.],
                [-0.42, 0., 0.],
            ),
            (
                [47, 46, 45],
                [-1.5, 1.5, -1.54],
                [1., 0., 0.],
                [0., 0., -0.42],
            ),
            (
                [27, 28, 29],
                [-1.5, -1.5, 1.54],
                [1., 0., 0.],
                [0., 0., 0.42],
            ),
        ];
        let vector = |[x, y, z]: [f64; 3]| Vector { x, y, z };
        let mut output = String::new();
        for (indices, origin, along, out) in rows {
            if !indices.iter().any(|index| focus.contains(index)) {
                continue;
            }
            let origin = vector(origin);
            let along = vector(along);
            let out = vector(out);
            let polygon = |start: f64, end: f64, inset: f64| {
                [
                    (start, inset),
                    (end, inset),
                    (end, 1. - inset),
                    (start, 1. - inset),
                ]
                .map(|(a, b)| {
                    view.camera
                        .rotate(origin.add(along.scale(a)).add(out.scale(b)))
                })
                .to_vec()
            };
            output.push_str(r#"<g data-foldout="true">"#);
            output.push_str(
                &SvgSurface {
                    vertices: polygon(0., 3., 0.),
                    color: "#111827".into(),
                    sticker_id: String::new(),
                }
                .svg(view, false),
            );
            for (column, index) in indices.into_iter().enumerate() {
                output.push_str(
                    &SvgSurface {
                        vertices: polygon(column as f64 + 0.08, column as f64 + 0.92, 0.1),
                        color: self.color(index).into(),
                        sticker_id: format!("diagram:{index}"),
                    }
                    .svg(view, false),
                );
            }
            output.push_str("</g>");
        }
        output
    }
}

/// Render a three-face 3×3 diagram from URFDLB facelets using the playback camera.
pub fn cube_diagram_svg(facelets: &str, focus: Option<&[usize]>) -> Result<String, PuzzleError> {
    let facelets = facelets.as_bytes();
    if facelets.len() != 54 || !facelets.iter().all(|color| FACES.contains(color)) {
        return Err(invalid("expected 54 URFDLB facelets"));
    }
    if focus.is_some_and(|indices| indices.iter().any(|&index| index >= facelets.len())) {
        return Err(invalid("diagram sticker index out of range"));
    }
    let diagram = Diagram { facelets, focus };
    let indices = (0..54)
        .map(|index| {
            let ([x, y, z], _) = sticker_geometry(index);
            (
                format!(
                    "cube-{}-{}-{}-{}",
                    x + 1,
                    y + 1,
                    z + 1,
                    char::from(FACES[index / 9])
                ),
                index,
            )
        })
        .collect::<HashMap<_, _>>();
    let mut model = player_frame("333", "", 0, 0.)?;
    for piece in model["pieces"].as_array_mut().unwrap() {
        for sticker in piece["stickers"].as_array_mut().unwrap() {
            let index = indices[sticker["id"].as_str().unwrap()];
            sticker["color"] = json!(diagram.color(index));
            sticker["id"] = json!(format!("diagram:{index}"));
        }
    }
    let view = SvgView::new("333", &model, CameraOffset::default());
    let cube = svg_geometry("333", &model, &view);
    let foldouts = diagram.foldouts(&view);
    Ok(format!(
        r#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 300 300" role="img" aria-label="Three-face cube diagram">{foldouts}{cube}</svg>"#
    ))
}
