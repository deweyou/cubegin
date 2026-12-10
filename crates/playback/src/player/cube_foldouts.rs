use super::{
    CameraOffset, Quaternion, SvgSurface, SvgView, Vector, invalid, player_frame, svg_geometry,
};
use cubegin_puzzle::{FACES, PuzzleError, events::base_event, sticker_geometry};

struct Sticker<'a> {
    vertices: [Vector; 4],
    normal: Vector,
    color: &'a str,
}

struct Face {
    name: char,
    normal: Vector,
    across: Vector,
    down: Vector,
}

struct Bounds {
    left: f64,
    right: f64,
    top: f64,
    bottom: f64,
}

impl Bounds {
    fn projected(view: &SvgView, vertices: &[Vector]) -> Self {
        Self::from_points(vertices.iter().map(|&vertex| view.project(vertex)))
    }

    fn from_points(points: impl IntoIterator<Item = [f64; 2]>) -> Self {
        let mut bounds = Self {
            left: f64::INFINITY,
            right: f64::NEG_INFINITY,
            top: f64::INFINITY,
            bottom: f64::NEG_INFINITY,
        };
        for [x, y] in points {
            bounds.left = bounds.left.min(x);
            bounds.right = bounds.right.max(x);
            bounds.top = bounds.top.min(y);
            bounds.bottom = bounds.bottom.max(y);
        }
        bounds
    }
}

const fn vector(x: f64, y: f64, z: f64) -> Vector {
    Vector { x, y, z }
}

const PANELS: [Face; 3] = [
    Face {
        name: 'L',
        normal: vector(-1., 0., 0.),
        across: vector(0., 0., 1.),
        down: vector(0., -1., 0.),
    },
    Face {
        name: 'B',
        normal: vector(0., 0., -1.),
        across: vector(-1., 0., 0.),
        down: vector(0., -1., 0.),
    },
    Face {
        name: 'D',
        normal: vector(0., -1., 0.),
        across: vector(1., 0., 0.),
        down: vector(0., 0., -1.),
    },
];

impl Face {
    fn cube(index: usize) -> Self {
        let to_vector = |[x, y, z]: [i8; 3]| vector(f64::from(x), f64::from(y), f64::from(z));
        let middle = index * 9 + 4;
        let (_, normal) = sticker_geometry(middle);
        let normal = to_vector(normal);
        Self {
            name: char::from(FACES[index]),
            normal,
            across: to_vector(sticker_geometry(middle + 1).0).add(normal.scale(-1.)),
            down: to_vector(sticker_geometry(middle + 3).0).add(normal.scale(-1.)),
        }
    }
}

fn hidden_faces(camera: Quaternion) -> [Face; 3] {
    let hidden = |near, far| {
        let first = Face::cube(near);
        if camera.rotate(first.normal).z <= 0. {
            first
        } else {
            Face::cube(far)
        }
    };
    let mut faces = [hidden(4, 1), hidden(5, 2), hidden(3, 0)];
    if camera.rotate(faces[0].normal).x > camera.rotate(faces[1].normal).x {
        faces.swap(0, 1);
    }
    faces
}

impl Face {
    fn panel_svg(
        &self,
        face: &Face,
        stickers: &[Sticker<'_>],
        size: f64,
        view: &SvgView,
        cube: &Bounds,
    ) -> String {
        let half = size / 2.;
        // Use the opposite visible sticker plane as the template so perspective
        // gives corresponding stickers the same size and edge angles.
        let center = self.normal.scale(-(half + 0.005));
        let on_panel = |x, y| {
            view.camera
                .rotate(center.add(self.across.scale(x)).add(self.down.scale(y)))
        };
        let quad = |extent: f64| {
            [
                (-extent, -extent),
                (extent, -extent),
                (extent, extent),
                (-extent, extent),
            ]
            .map(|(x, y)| on_panel(x, y))
        };
        let backing = SvgSurface {
            vertices: quad(half).to_vec(),
            color: "#111827".into(),
            sticker_id: String::new(),
        };
        let mut projected = stickers
            .iter()
            .filter(|sticker| sticker.normal.dot(face.normal) > 1e-6)
            .map(|sticker| {
                let depth = sticker
                    .vertices
                    .iter()
                    .map(|point| face.normal.dot(*point))
                    .sum::<f64>();
                let vertices = sticker
                    .vertices
                    .map(|point| on_panel(face.across.dot(point), face.down.dot(point)))
                    .to_vec();
                (
                    depth,
                    SvgSurface {
                        vertices,
                        color: sticker.color.into(),
                        sticker_id: String::new(),
                    },
                )
            })
            .collect::<Vec<_>>();
        // Match the layering seen from outside the hidden face as pieces turn.
        projected.sort_by(|a, b| a.0.total_cmp(&b.0));
        // Box-model stickers are inset 0.08 cubie widths from the outer grid edges.
        let panel = Bounds::projected(view, &quad(half - 0.08));
        let width = cube.right - cube.left;
        let height = cube.bottom - cube.top;
        // Keep the exposed edges close to the cube at different render sizes.
        let (x, y) = match self.name {
            'L' => (
                cube.left - 0.06 * width - panel.left,
                cube.top - 0.02 * height - panel.top,
            ),
            'B' => (
                cube.right + 0.075 * width - panel.right,
                cube.top - 0.015 * height - panel.top,
            ),
            'D' => (
                (cube.left + cube.right - panel.left - panel.right) / 2.,
                cube.bottom + 0.08 * height - panel.bottom,
            ),
            _ => unreachable!("a hidden cube face"),
        };
        let mut svg = format!(
            r#"<g data-foldout-face="{}" transform="translate({x:.3} {y:.3})" opacity="0.48" pointer-events="none">"#,
            face.name
        );
        let backing = backing.svg(view, false);
        let clip = format!("cube-foldout-{size}-{}", self.name);
        svg.push_str(&format!(
            r##"<defs><clipPath id="{clip}">{backing}</clipPath></defs><g clip-path="url(#{clip})">"##
        ));
        for (_, sticker) in projected {
            svg.push_str(&format!(
                r##"<polygon points="{}" fill="{}" stroke="#667589" stroke-opacity=".35" stroke-width=".6"/>"##,
                sticker.points(view), sticker.color
            ));
        }
        svg.push_str("</g></g>");
        svg
    }
}

/// Render cube playback with the opposite faces projected beside the cube.
pub fn player_svg_with_foldouts(
    event: &str,
    algorithm: &str,
    completed: usize,
    progress: f64,
    camera_offset: CameraOffset,
) -> Result<String, PuzzleError> {
    let puzzle = base_event(event)?;
    if !puzzle.as_bytes()[0].is_ascii_digit() {
        return Err(invalid("foldouts require a cube event"));
    }
    if !camera_offset.yaw.is_finite() || !camera_offset.pitch.is_finite() {
        return Err(invalid("invalid camera offset"));
    }
    let model = player_frame(event, algorithm, completed, progress)?;
    let view = SvgView::new(puzzle, &model, camera_offset);
    // Keep the panels readable when the cube itself is viewed edge-on.
    let panel_view = SvgView::new(puzzle, &model, CameraOffset::default());
    let size = f64::from(puzzle.as_bytes()[0] - b'0');
    let half = size / 2.;
    let corners = std::array::from_fn::<_, 8, _>(|index| {
        let [x, y, z] = [1, 2, 4].map(|axis| if index & axis == 0 { -half } else { half });
        view.camera.rotate(vector(x, y, z))
    });
    let cube_bounds = Bounds::projected(&view, &corners);
    let mut stickers = Vec::new();
    for piece in model["pieces"].as_array().unwrap() {
        let position: Vector = serde_json::from_value(piece["position"].clone()).unwrap();
        let orientation: Quaternion = serde_json::from_value(piece["orientation"].clone()).unwrap();
        for sticker in piece["stickers"].as_array().unwrap() {
            let local: [Vector; 4] = serde_json::from_value(sticker["polygon"].clone()).unwrap();
            let center = local.into_iter().reduce(Vector::add).unwrap();
            stickers.push(Sticker {
                vertices: local.map(|vertex| orientation.rotate(vertex).add(position)),
                normal: orientation.rotate(center.norm()),
                color: sticker["color"].as_str().unwrap(),
            });
        }
    }
    let panels: String = PANELS
        .iter()
        .zip(hidden_faces(view.camera))
        .map(|(panel, face)| panel.panel_svg(&face, &stickers, size, &panel_view, &cube_bounds))
        .collect();
    let cube = svg_geometry(puzzle, &model, &view);
    Ok(format!(
        r#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="-64 10 432 382" role="img" aria-label="Puzzle animation frame">{cube}{panels}</svg>"#
    ))
}
