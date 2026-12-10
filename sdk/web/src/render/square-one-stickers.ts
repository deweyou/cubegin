import { BufferGeometry, Float32BufferAttribute, Vector3 } from 'three'

export const squareOneClearance = 0.004
const bevelHeight = 0.017

const squareOneColors: Record<string, string> = {
  '#111827': '#141416',
  '#4b5563': '#29292d',
  '#ffff00': '#1d1d1f',
  '#ffffff': '#f7f7f7',
  '#0000ff': '#324ddb',
  '#ff0000': '#e12020',
  '#00ff00': '#23bb16',
  '#ff8000': '#ed861d',
}

export function squareOneColor(color: string) {
  return squareOneColors[color] ?? color
}

function centroid(vertices: Vector3[]) {
  return vertices.reduce((sum, vertex) => sum.add(vertex), new Vector3()).multiplyScalar(1 / vertices.length)
}

export function roundedPolygon(polygon: Vector3[], cornerRadius: number | ((corner: Vector3) => number)) {
  return polygon.flatMap((corner, index) => {
    const previous = polygon[(index + polygon.length - 1) % polygon.length]!
    const next = polygon[(index + 1) % polygon.length]!
    const requestedRadius = typeof cornerRadius === 'number' ? cornerRadius : cornerRadius(corner)
    const radius = Math.min(requestedRadius, corner.distanceTo(previous) * 0.27, corner.distanceTo(next) * 0.27)
    const start = corner.clone().addScaledVector(previous.clone().sub(corner).normalize(), radius)
    const end = corner.clone().addScaledVector(next.clone().sub(corner).normalize(), radius)
    return [0, 0.25, 0.5, 0.75, 1].map(t => start.clone().multiplyScalar((1 - t) ** 2)
      .addScaledVector(corner, 2 * t * (1 - t)).addScaledVector(end, t ** 2))
  })
}

export function roundedSquareOneSticker(polygon: Vector3[], normal: Vector3) {
  const rounded = roundedPolygon(polygon, 0.075)
  const center = centroid(polygon)
  const top = rounded.map(vertex => vertex.clone().lerp(center, 0.054).addScaledVector(normal, bevelHeight))
  const vertices = [...top, ...rounded]
  const count = top.length
  const indices = top.slice(2).flatMap((_, index) => [0, index + 1, index + 2])
  for (let i = 0; i < count; i++) {
    const next = (i + 1) % count
    indices.push(i, count + i, count + next, i, count + next, next)
  }
  const geometry = new BufferGeometry()
  geometry.setAttribute('position', new Float32BufferAttribute(vertices.flatMap(vertex => vertex.toArray()), 3))
  geometry.setAttribute('color', new Float32BufferAttribute(vertices.flatMap((_, index) => index < count ? [1, 1, 1] : [0.54, 0.54, 0.54]), 3))
  geometry.setIndex(indices)
  return { geometry, vertices }
}
