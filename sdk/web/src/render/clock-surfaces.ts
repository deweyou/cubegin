import { BufferGeometry, Color, Float32BufferAttribute, ShapeUtils, Vector2, Vector3 } from 'three'
import type { Camera, Object3D } from 'three'

interface Surface {
  vertices: Vector3[]
  color: string
  kind?: 'rim' | 'bevel'
}

export interface ClockSurface extends Surface {
  owner: Object3D
}

interface ClockSticker {
  face: string
  color: string
  polygon: { x: number, y: number, z: number }[]
}

export const clockFaceLift = 0.12
export const clockCornerOffset = 0.78
const clockCaseRadius = 1.3
const clockCornerRadius = 0.368
const clockFaceScale = 0.987

function trimClockCorner(point: Vector3) {
  const radius = Math.hypot(point.x, point.y)
  if (radius <= clockCaseRadius) return point

  // Intersect the existing outline ray with the smaller corner cap.
  const along = clockCornerOffset * (Math.abs(point.x) + Math.abs(point.y)) / radius
  const acrossSquared = 2 * clockCornerOffset ** 2 - along ** 2
  const cap = acrossSquared <= clockCornerRadius ** 2
    ? along + Math.sqrt(clockCornerRadius ** 2 - acrossSquared)
    : clockCaseRadius
  const scale = Math.min(radius, Math.max(clockCaseRadius, cap)) / radius
  return new Vector3(point.x * scale, point.y * scale, point.z)
}

function wall(from: Vector3[], to: Vector3[], color: string, kind: 'rim' | 'bevel') {
  const base = new Color(color)
  const tint = new Color()
  return from.map<Surface>((start, index) => {
    const next = (index + 1) % from.length
    const edge = from[next]!.clone().sub(start).normalize()
    const light = edge.x * 0.7 + edge.y * 0.45
    return {
      vertices: [start, from[next]!, to[next]!, to[index]!],
      color: tint.copy(base).multiplyScalar(0.93 + 0.28 * light).getStyle(),
      kind,
    }
  })
}

function ring(radius: number, z: number, segments: number, grip = false) {
  return Array.from({ length: segments }, (_, index) => {
    const angle = index / segments * Math.PI * 2
    const r = grip && index % 3 === 0 ? radius - 0.013 : radius
    return new Vector3(Math.cos(angle) * r, Math.sin(angle) * r, z)
  })
}

export function clockWheelSurfaces() {
  // The recessed facets stay attached to the wheel as its corner dial turns.
  const lowerEdge = ring(0.353, -0.177, 72)
  const lowerGrip = ring(0.389, -0.135, 72, true)
  const upperGrip = ring(0.389, 0.135, 72, true)
  const upperEdge = ring(0.353, 0.177, 72)
  return [
    ...wall(lowerEdge, lowerGrip, '#4f6379', 'rim'),
    ...wall(lowerGrip, upperGrip, '#343f50', 'rim'),
    ...wall(upperGrip, upperEdge, '#667d96', 'rim'),
    { vertices: lowerEdge, color: '#3a4c63' },
    { vertices: upperEdge, color: '#3a4c63' },
  ]
}

export function clockCaseSurfaces(outline: Vector3[], originalHalfDepth: number) {
  const face = originalHalfDepth + clockFaceLift
  const profiles = [
    { z: -face, scale: clockFaceScale },
    { z: -face + 0.032, scale: 1 },
    { z: -0.012, scale: 1 },
    { z: -0.006, scale: 0.989 },
    { z: 0.006, scale: 0.989 },
    { z: 0.012, scale: 1 },
    { z: face - 0.032, scale: 1 },
    { z: face, scale: clockFaceScale },
  ]
  const colors = ['#7b97b3', '#435a73', '#526e8b', '#1c2636', '#3e5572', '#293e59', '#4e7198']
  const contour = outline.map(trimClockCorner)
  const rings = profiles.map(profile => contour.map(point => new Vector3(
    point.x * profile.scale, point.y * profile.scale, profile.z,
  )))
  return colors.flatMap((color, index) => wall(rings[index]!, rings[index + 1]!, color, 'rim'))
}

export function clockPinSeatSurfaces(faceDepth: number) {
  return [-1, 1].flatMap(sign => {
    const foot = ring(0.095, sign * (faceDepth + 0.007), 32)
    const rim = ring(0.087, sign * (faceDepth + 0.017), 32)
    const opening = ring(0.074, sign * (faceDepth + 0.017), 32)
    return [
      ...wall(foot, rim, '#65839b', 'bevel'),
      ...wall(rim, opening, '#b1c9d8', 'bevel'),
    ]
  })
}

export function clockPinColor(color: string, highlight: boolean) {
  const cap = new Color(color)
  return highlight ? cap.lerp(new Color('#fff3c7'), 0.62).getStyle() : cap.getStyle()
}

export function clockArtwork(sticker: ClockSticker): Surface[] {
  const { face } = sticker
  const front = face.startsWith('front-')
  const sign = front ? 1 : -1
  const vertices = sticker.polygon.map(({ x, y, z }) => new Vector3(x, y, z))
  if (face.endsWith('-body-border')) {
    const outline = vertices.map(trimClockCorner).map(({ x, y, z }) =>
      new Vector3(x * clockFaceScale, y * clockFaceScale, z),
    )
    return [{ vertices: outline, color: front ? '#203d60' : '#90aac2' }]
  }
  if (face.endsWith('-dial-border')) {
    const lip = ring(0.266, sign * 0.016, 48)
    const shoulder = ring(0.251, sign * 0.021, 48)
    const recess = ring(0.229, sign * 0.002, 48)
    return [
      { vertices, color: front ? '#183451' : '#7394ad' },
      ...wall(lip, shoulder, front ? '#5a7a9b' : '#a0b8cc', 'bevel'),
      ...wall(shoulder, recess, front ? '#365471' : '#678ba8', 'bevel'),
    ]
  }
  if (/^(front|back)-dial-\d+$/.test(face)) {
    return [{ vertices: ring(0.230, sign * 0.003, 48), color: sticker.color }]
  }
  if (face.endsWith('-hand')) {
    vertices.forEach(vertex => { vertex.x *= 0.85 })
  }
  if (face.endsWith('-hand-hub')) {
    const base = ring(0.038, sign * 0.008, 24)
    const crown = ring(0.028, sign * 0.018, 24)
    return [
      ...wall(base, crown, '#95a9b9', 'bevel'),
      { vertices: crown, color: '#b6c9d6' },
      { vertices: ring(0.012, sign * 0.019, 18), color: '#526a80' },
    ]
  }
  if (face.endsWith('-pin-rim')) {
    const stem = ring(0.058, sign * -0.094, 32)
    const shoulder = ring(0.072, sign * 0.014, 32)
    const lip = ring(0.064, sign * 0.029, 32)
    return [
      ...wall(stem, shoulder, '#253846', 'bevel'),
      ...wall(shoulder, lip, '#805c18', 'bevel'),
    ]
  }
  if (face.endsWith('-pin')) {
    return [{ vertices: ring(0.064, sign * 0.030, 32), color: clockPinColor(sticker.color, false) }]
  }
  if (face.endsWith('-pin-highlight')) {
    const spot = ring(0.013, sign * 0.031, 18)
    spot.forEach(point => { point.x -= 0.017; point.y += 0.018 })
    return [{ vertices: spot, color: clockPinColor(sticker.color, true) }]
  }
  return [{ vertices, color: sticker.color }]
}

export function clockGeometry(surfaces: Surface[]) {
  const geometry = new BufferGeometry()
  const positions: number[] = []
  const colors: number[] = []
  const indices: number[] = []
  const color = new Color()
  for (const { vertices, kind, color: fill } of surfaces) {
    const offset = positions.length / 3
    const triangles = kind ? [0, 1, 2, 0, 2, 3] : ShapeUtils.triangulateShape(
      vertices.map(vertex => new Vector2(vertex.x, vertex.y)), [],
    ).flat()
    color.set(fill)
    for (const point of vertices) {
      positions.push(point.x, point.y, point.z)
      colors.push(color.r, color.g, color.b)
    }
    indices.push(...triangles.map(index => offset + index))
  }
  geometry.setAttribute('position', new Float32BufferAttribute(positions, 3))
  geometry.setAttribute('color', new Float32BufferAttribute(colors, 3))
  geometry.setIndex(indices)
  return geometry
}

export function paintClockSurfaces(
  svg: SVGSVGElement, camera: Camera, boardNormal: Vector3, surfaces: ClockSurface[],
) {
  const { width, height } = svg.viewBox.baseVal
  const towardCamera = boardNormal.dot(camera.position.clone().normalize())
  const side = Math.sign(towardCamera)
  const projected = new Vector3()
  const across = new Vector3()
  const outward = new Vector3()
  const layers = surfaces.flatMap(surface => {
    if (surface.kind !== 'rim' && Math.abs(towardCamera) <= 1e-9) return []
    const vertices = surface.vertices.map(vertex => vertex.clone().applyMatrix4(surface.owner.matrixWorld))
    if (surface.kind === 'rim') {
      outward.subVectors(vertices[1]!, vertices[0]!).cross(across.subVectors(vertices[2]!, vertices[0]!))
      if (outward.dot(across.subVectors(camera.position, vertices[0]!)) <= 0) return []
    }
    const height = vertices.reduce((sum, vertex) => sum + vertex.dot(boardNormal), 0) / vertices.length
    const layer = surface.kind === 'rim' ? 0 : Math.round(height * side * 1e9)
    const depth = surface.kind === 'rim'
      ? vertices.reduce((sum, vertex) => sum + projected.copy(vertex).applyMatrix4(camera.matrixWorldInverse).z, 0) / vertices.length
      : 0
    return [{ vertices, layer, depth, color: surface.color, kind: surface.kind }]
  })
  // The face planes overlap in order of height above the board, even during a flip.
  layers.sort((a, b) => a.layer - b.layer || a.depth - b.depth)
  const paths = document.createDocumentFragment()
  for (const { vertices, color, kind } of layers) {
    const points = vertices.map(vertex => {
      projected.copy(vertex).project(camera)
      return `${projected.x * width / 2},${-projected.y * height / 2}`
    })
    const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
    path.setAttribute('d', `M${points.join('L')}Z`)
    path.setAttribute('fill', color)
    // Neighboring facets share edges. A hairline stroke closes the SVG antialiasing gaps.
    if (kind) {
      path.setAttribute('stroke', color)
      path.setAttribute('stroke-width', '0.42')
      path.setAttribute('stroke-linejoin', 'round')
    }
    paths.append(path)
  }
  svg.append(paths)
}
