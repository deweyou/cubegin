import type { PlayerModel } from '../index.js'
import {
  BoxGeometry, BufferGeometry, DoubleSide, Float32BufferAttribute, Group, Mesh,
  MathUtils, MeshBasicMaterial, OrthographicCamera, PerspectiveCamera, Quaternion, Scene, Vector3,
  WebGLRenderer,
} from 'three'
import type { Camera } from 'three'
import { OrbitControls } from 'three/addons/controls/OrbitControls.js'
import { ConvexGeometry } from 'three/addons/geometries/ConvexGeometry.js'
import { SVGRenderer } from 'three/addons/renderers/SVGRenderer.js'
import { isDiagramView } from './render-workbench.js'
import type { CameraMode, CameraOrbit, PuzzleView } from './render-workbench.js'
import { dimmedStickerColor } from './puzzle-appearance.js'
import type { FaceAppearance, PuzzleFace } from './puzzle-appearance.js'
import { roundedPolygon, roundedSquareOneSticker, squareOneClearance, squareOneColor } from './square-one-stickers.js'
import { clockArtwork, clockCaseSurfaces, clockCornerOffset, clockFaceLift, clockGeometry, clockPinColor, clockPinSeatSurfaces, clockWheelSurfaces, paintClockSurfaces } from './clock-surfaces.js'
import type { ClockSurface } from './clock-surfaces.js'

export interface CameraPosition { x: number, y: number, z: number }
interface Point { x: number, y: number, z: number }
interface Rotation extends Point { w: number }
interface Sticker { id: string, face: string, color: string, polygon: Point[] }
interface Piece {
  id: string
  position: Point
  orientation: Rotation
  body?: { type: 'box', size: number, color: string } | { type: 'cylinder', radius: number, depth: number, color: string }
  stickers: Sticker[]
}
interface Plane { face: string, normal: Vector3, depth: number }

export interface PuzzlePresentation {
  view: PuzzleView
  camera: CameraMode
  distances: Record<string, number>
  hidden: boolean
  topFromApex?: boolean
  showLowerLayers?: boolean
  foldWidth?: number
  hiddenFaceRing?: boolean
  cameraOrbit?: CameraOrbit
}

const vector = ({ x, y, z }: Point) => new Vector3(x, y, z)
const pieces = (model: PlayerModel) => model.pieces as unknown as Piece[]
const cubeCornerRadiusRatio = 0.17
const cubeTopCornerRadiusRatio = 0.24
const cubeDiagramGapRatio = 0.015
const diagramUp = new Vector3(0, 1, 0)
const diagramAlignmentTolerance = 0.0001

function polygonGeometry(vertices: Vector3[], indices = vertices.slice(2).flatMap((_, i) => [0, i + 1, i + 2])) {
  const geometry = new BufferGeometry()
  geometry.setAttribute('position', new Float32BufferAttribute(vertices.flatMap(p => p.toArray()), 3))
  geometry.setIndex(indices)
  return geometry
}

function roundCubeTopOutline(point: Vector3, edge: number, radius: number) {
  const inset = edge - radius
  const x = Math.abs(point.x) - inset
  const z = Math.abs(point.z) - inset
  if (x <= 0 || z <= 0) return
  const distance = Math.hypot(x, z)
  if (distance <= radius) return
  point.x = Math.sign(point.x) * (inset + x * radius / distance)
  point.z = Math.sign(point.z) * (inset + z * radius / distance)
}

function cubeDiagramTop(position: Vector3, top: Plane, size: number) {
  const edge = top.depth
  const half = size / 2
  const gap = size * cubeDiagramGapRatio
  const y = top.depth + 0.02
  const [x1, x2] = cubeDiagramSpan(position.x, edge, half, gap)
  const [z1, z2] = cubeDiagramSpan(position.z, edge, half, gap)
  return roundedPolygon(
    [new Vector3(x1, y, z1), new Vector3(x2, y, z1), new Vector3(x2, y, z2), new Vector3(x1, y, z2)],
    corner => Math.max(Math.abs(corner.x), Math.abs(corner.z)) >= edge ? 0 : size * 0.19,
  )
}

function cubeDiagramSpan(center: number, edge: number, half: number, gap: number): [number, number] {
  return [
    center - half <= -edge + gap ? -edge : center - half + gap,
    center + half >= edge - gap ? edge : center + half - gap,
  ]
}

function cubeDiagramRim(position: Vector3, fold: Fold, size: number) {
  const { target, acrossHinge, hingeRadius: edge } = fold
  const tangent = new Vector3().crossVectors(target.normal, acrossHinge)
  const [start, end] = cubeDiagramSpan(position.dot(tangent), edge, size / 2, size * cubeDiagramGapRatio)
  const width = size * 0.32
  const point = (across: number, outward: number) => tangent.clone().multiplyScalar(across)
    .addScaledVector(acrossHinge, edge + outward).addScaledVector(target.normal, target.depth + 0.02)
  const endCurve = (boundary: number, sign: number) => {
    const atCorner = Math.abs(boundary) >= edge
    const radius = size * (atCorner ? cubeTopCornerRadiusRatio : 0.09)
    const outside = atCorner ? boundary + sign * width : boundary
    return Array.from({ length: 9 }, (_, i) => {
      const angle = (atCorner ? Math.PI / 4 : Math.PI / 2) * i / 8
      return point(outside - sign * radius * (1 - Math.sin(angle)), width - radius * (1 - Math.cos(angle)))
    })
  }
  return [point(start, 0), point(end, 0), ...endCurve(end, 1).reverse(), ...endCurve(start, -1)]
}

function outerCornerGeometry(size: number, signs: Vector3) {
  const half = size / 2
  const tip = signs.clone().multiplyScalar(half)
  const vertices: Vector3[] = []
  for (const x of [-half, half]) {
    for (const y of [-half, half]) {
      for (const z of [-half, half]) {
        if (x !== tip.x || y !== tip.y || z !== tip.z) vertices.push(new Vector3(x, y, z))
      }
    }
  }
  // A quadratic triangular patch replaces only the tip and meets the three flat faces tangentially.
  const inset = size * cubeCornerRadiusRatio
  const segments = 6
  for (let i = 0; i <= segments; i++) {
    for (let j = 0; j <= segments - i; j++) {
      const u = i / segments
      const v = j / segments
      const w = 1 - u - v
      vertices.push(new Vector3(half - inset * u ** 2, half - inset * v ** 2, half - inset * w ** 2).multiply(signs))
    }
  }
  return new ConvexGeometry(vertices)
}

function cubeTopBodyGeometry(size: number, signs: Vector3) {
  const half = size / 2
  const radius = size * cubeTopCornerRadiusRatio
  const inset = half - radius
  const segments = 8
  const axes = ['x', 'y', 'z'] as const
  const edgeAxis = axes.find(axis => signs[axis] === 0)
  if (edgeAxis) {
    const [first, second] = axes.filter(axis => axis !== edgeAxis) as [typeof axes[number], typeof axes[number]]
    const vertices: Vector3[] = []
    for (const cap of [-half, half]) {
      const point = (a: number, b: number) => {
        const vertex = new Vector3()
        vertex[edgeAxis] = cap
        vertex[first] = a * signs[first]
        vertex[second] = b * signs[second]
        return vertex
      }
      vertices.push(point(-half, -half), point(-half, half), point(half, -half))
      for (let i = 0; i <= segments; i++) {
        const angle = i / segments * Math.PI / 2
        vertices.push(point(inset + radius * Math.cos(angle), inset + radius * Math.sin(angle)))
      }
    }
    return new ConvexGeometry(vertices)
  }
  const vertices = [
    new Vector3(-half, -half, -half), new Vector3(half, -half, -half),
    new Vector3(-half, half, -half), new Vector3(-half, -half, half),
  ]
  for (let i = 0; i <= segments; i++) {
    const angle = i / segments * Math.PI / 2
    const a = inset + radius * Math.cos(angle)
    const b = inset + radius * Math.sin(angle)
    vertices.push(new Vector3(-half, a, b), new Vector3(a, -half, b), new Vector3(a, b, -half))
    for (let j = 0; j <= segments - i; j++) {
      vertices.push(new Vector3(i, j, segments - i - j).normalize().multiplyScalar(radius).addScalar(inset))
    }
  }
  return new ConvexGeometry(vertices.map(vertex => vertex.multiply(signs)))
}

function facePlane(sticker: Sticker, piece: Piece): Plane | undefined {
  const points = sticker.polygon.map(p => vector(p).applyQuaternion(
    new Quaternion(piece.orientation.x, piece.orientation.y, piece.orientation.z, piece.orientation.w),
  ).add(vector(piece.position)))
  const [a, b, c] = points
  if (!a || !b || !c) return
  const normal = b.clone().sub(a).cross(c.clone().sub(a)).normalize()
  if (normal.dot(a) < 0) normal.negate()
  return { face: sticker.face, normal, depth: normal.dot(a) }
}

interface Fold {
  target: Plane
  hinge: Vector3
  rotation: Quaternion
  acrossHinge: Vector3
  hingeRadius: number
}

function unfold(source: Plane, target: Plane): Fold {
  const alignment = source.normal.dot(target.normal)
  const acrossHinge = source.normal.clone().addScaledVector(target.normal, -alignment)
  const hinge = target.normal.clone().multiplyScalar(target.depth)
    .addScaledVector(acrossHinge, (source.depth - alignment * target.depth) / acrossHinge.lengthSq())
  const hingeRadius = hinge.dot(acrossHinge.normalize())
  return { target, hinge, acrossHinge, hingeRadius, rotation: new Quaternion().setFromUnitVectors(source.normal, target.normal) }
}

interface HiddenPanel {
  center: Vector3
  translation: Vector3
  rotation: Quaternion
}

function hiddenRing(planes: Iterable<Plane>, camera: PerspectiveCamera, distances: Record<string, number>, size: number) {
  const panels = new Map<string, HiddenPanel>()
  const direction = camera.position.clone().normalize()
  const right = new Vector3(1, 0, 0).applyQuaternion(camera.quaternion)
  const up = new Vector3(0, 1, 0).applyQuaternion(camera.quaternion)
  const faces = [...planes]
  const rear = faces.reduce((furthest, face) =>
    face.normal.dot(direction) < furthest.normal.dot(direction) ? face : furthest)

  // The five neighbors of the rear face form a ring around the silhouette.
  const ring = faces.filter(face => face !== rear && face.normal.dot(rear.normal) > 0).map(face => {
    const depth = face.normal.dot(direction)
    const radial = face.normal.clone().addScaledVector(direction, -depth).normalize()
    return { face, depth, radial, angle: Math.atan2(radial.dot(right), -radial.dot(up)) }
  }).sort((a, b) => a.angle - b.angle)
  const bottom = ring.reduce((closest, face, index) =>
    Math.abs(face.angle) < Math.abs(ring[closest]!.angle) ? index : closest, 0)

  for (const [index, slot] of ['D', 'DBR', 'BR', 'BL', 'DBL'].entries()) {
    const entry = ring[(bottom + index) % ring.length]
    const spacing = distances[slot]
    if (!entry || !spacing) continue
    const { face, depth, radial } = entry
    const center = face.normal.clone().multiplyScalar(face.depth)
    const radius = size * (0.225 + spacing / 360)
    const perspective = 1 - center.dot(direction) / camera.position.length()
    const translation = radial.clone().multiplyScalar(radius * perspective - center.dot(radial))
    const rotation = new Quaternion()
    if (depth > -0.25) {
      // Keep nearly edge-on panels readable while the camera orbits.
      const tilted = radial.clone().multiplyScalar(Math.sqrt(1 - 0.25 ** 2)).addScaledVector(direction, -0.25)
      rotation.setFromUnitVectors(face.normal, tilted)
    }
    panels.set(face.face, { center, translation, rotation })
  }
  return panels
}

export function createPuzzleScene(
  host: HTMLElement,
  pixelRatio = Math.min(window.devicePixelRatio, 2),
  onCameraChange?: (position: CameraPosition) => void,
) {
  const canvas = document.createElement('canvas')
  const context = canvas.getContext('webgl2', { antialias: true, alpha: true })
  const renderer = context
    ? new WebGLRenderer({ canvas, context, antialias: true, alpha: true })
    : new SVGRenderer()
  if (renderer instanceof WebGLRenderer) renderer.setPixelRatio(pixelRatio)
  renderer.domElement.setAttribute('aria-hidden', 'true')
  renderer.domElement.style.display = 'block'
  host.append(renderer.domElement)

  const scene = new Scene()
  const puzzle = new Group()
  const overlays = new Group()
  scene.add(puzzle, overlays)
  const perspective = new PerspectiveCamera(8, 1, 0.01, 100)
  const orthographic = new OrthographicCamera(-1, 1, 1, -1, 0.01, 100)
  // Preserve the existing framing when changing from the original 28° field of view.
  const lensDistanceScale = Math.tan(MathUtils.degToRad(14)) / Math.tan(MathUtils.degToRad(perspective.fov / 2))
  function createControls() {
    const controls = new OrbitControls(perspective, renderer.domElement as HTMLElement)
    controls.enablePan = false
    controls.autoRotateSpeed = 1.35
    controls.minPolarAngle = 0.12
    controls.maxPolarAngle = Math.PI - 0.12
    controls.addEventListener('change', invalidate)
    if (onCameraChange) controls.addEventListener('end', () => onCameraChange(perspective.position.clone()))
    return controls
  }
  let controls = createControls()
  const materials = new Map<string, MeshBasicMaterial>()
  const bodies = new Map<string, BufferGeometry>()
  const cubeEdgeBodies = new Map<Mesh, { perspective: BufferGeometry, top: BufferGeometry }>()
  const plainSurfaces: BufferGeometry[] = []
  const clockSurfaces: ClockSurface[] = []
  const clockPins = new Map<string, {
    index: number
    highlight: boolean
    surface: ClockSurface
    mesh?: Mesh<BufferGeometry, MeshBasicMaterial>
  }[]>()
  const clockSides = new Map<string, number>()
  const clockWheels = new Map<string, Group>()
  const clockBoardInverse = new Quaternion()
  const planes = new Map<string, Plane>()
  const faceMaterials = new Map<string, { color: string, surface: MeshBasicMaterial, overlay: MeshBasicMaterial }>()
  const oppositeFaces = new Map<string, string>()
  const groups = new Map<string, Group>()
  const joinedCubeDiagrams: Mesh<BufferGeometry, MeshBasicMaterial>[] = []
  const tiles: {
    owner: Group
    mesh: Mesh<BufferGeometry, MeshBasicMaterial>
    overlay: Mesh<BufferGeometry, MeshBasicMaterial>
    diagram: Mesh<BufferGeometry, MeshBasicMaterial>
    outline: Mesh<BufferGeometry, MeshBasicMaterial>
    vertices: Vector3[]
    diagramVertices: Vector3[]
    normal: Vector3
    middleSlice: boolean
    cubeSize?: number
  }[] = []
  const world = new Vector3()
  const normal = new Vector3()
  const center = new Vector3()
  const rotation = new Quaternion()
  let model: PlayerModel | undefined
  let squareOneStyle = false
  let presentation: PuzzlePresentation | undefined
  let diagramTop: Plane | undefined
  let folds = new Map<string, Fold>()
  let raf = 0
  let last = 0
  let frameRequested = false
  let aspect = 1
  let activeCamera: Camera = perspective

  function material(color: string, opacity = 1, vertexColors = false, identity = color) {
    const key = `${identity}:${opacity}:${vertexColors}`
    let value = materials.get(key)
    if (!value) {
      value = new MeshBasicMaterial({
        color, side: DoubleSide, transparent: opacity < 1, opacity, vertexColors,
        depthWrite: opacity > 0.9, forceSinglePass: opacity > 0.9,
      })
      materials.set(key, value)
    }
    return value
  }

  function setFaceAppearance(faces: Record<string, FaceAppearance>, unselectedColor = dimmedStickerColor) {
    for (const [face, entry] of faceMaterials) {
      const appearance = faces[face]
      const color = appearance?.visibility === 'dimmed' ? unselectedColor : appearance?.color ?? entry.color
      const visible = appearance?.visibility !== 'hidden'
      entry.surface.color.set(color)
      entry.overlay.color.set(color)
      entry.surface.visible = visible
      entry.overlay.visible = visible
    }
    invalidate()
  }

  function releaseModel() {
    for (const tile of tiles) {
      tile.mesh.geometry.dispose()
      tile.overlay.geometry.dispose()
      tile.diagram.geometry.dispose()
      tile.outline.geometry.dispose()
    }
    for (const geometry of plainSurfaces) geometry.dispose()
    for (const geometry of bodies.values()) geometry.dispose()
    for (const value of materials.values()) value.dispose()
    tiles.length = 0
    plainSurfaces.length = 0
    clockSurfaces.length = 0
    clockPins.clear()
    clockSides.clear()
    clockWheels.clear()
    groups.clear()
    bodies.clear()
    cubeEdgeBodies.clear()
    materials.clear()
    planes.clear()
    faceMaterials.clear()
    oppositeFaces.clear()
    puzzle.clear()
    overlays.clear()
  }

  function addClockSurfaces(owner: Group, surfaces: Omit<ClockSurface, 'owner'>[]) {
    clockSurfaces.push(...surfaces.map(surface => ({ ...surface, owner })))
    if (renderer instanceof WebGLRenderer && surfaces.length) {
      const geometry = clockGeometry(surfaces)
      plainSurfaces.push(geometry)
      owner.add(new Mesh(geometry, material('#ffffff', 1, true)))
    }
  }

  function loadClockPiece(piece: Piece, group: Group) {
    clockSides.set(piece.id, Math.sign(piece.position.z))
    if (piece.id === 'clock-board-rim') {
      const outline = piece.stickers.map(sticker => vector(sticker.polygon[0]!))
      const halfDepth = outline[0]!.z
      addClockSurfaces(group, clockCaseSurfaces(outline, halfDepth))
      const wheelSurfaces = clockWheelSurfaces()
      const seatSurfaces = clockPinSeatSurfaces(halfDepth + clockFaceLift)
      for (const [index, x, y] of [[0, -1, 1], [2, 1, 1], [6, -1, -1], [8, 1, -1]] as const) {
        const wheel = new Group()
        wheel.position.set(x * clockCornerOffset, y * clockCornerOffset, 0)
        group.add(wheel)
        clockWheels.set(`clock-hand-${index}`, wheel)
        addClockSurfaces(wheel, wheelSurfaces)

        const seat = new Group()
        seat.position.copy(wheel.position).multiplyScalar(0.5)
        group.add(seat)
        addClockSurfaces(seat, seatSurfaces)
      }
      return
    }
    const artwork: Omit<ClockSurface, 'owner'>[] = []
    const pins: NonNullable<ReturnType<typeof clockPins.get>> = []
    piece.stickers.forEach((sticker, index) => {
      const surfaces = clockArtwork(sticker)
      if (!/-(pin|pin-highlight)$/.test(sticker.face)) {
        artwork.push(...surfaces)
        return
      }
      const surface = { ...surfaces[0]!, owner: group }
      clockSurfaces.push(surface)
      let mesh: Mesh<BufferGeometry, MeshBasicMaterial> | undefined
      if (renderer instanceof WebGLRenderer) {
        const geometry = polygonGeometry(surface.vertices)
        plainSurfaces.push(geometry)
        mesh = new Mesh(geometry, material(surface.color))
        group.add(mesh)
      }
      pins.push({ index, highlight: sticker.face.endsWith('-pin-highlight'), surface, mesh })
    })
    addClockSurfaces(group, artwork)
    if (pins.length) clockPins.set(piece.id, pins)
  }

  function load(base: PlayerModel, { squareOneStyle: useSquareOneStyle = false, roundedStickers = false, clockStyle = false }: {
    squareOneStyle?: boolean
    roundedStickers?: boolean
    clockStyle?: boolean
  } = {}): PuzzleFace[] {
    releaseModel()
    model = base
    squareOneStyle = useSquareOneStyle
    for (const piece of pieces(base)) {
      const group = new Group()
      puzzle.add(group)
      groups.set(piece.id, group)
      if (clockStyle) {
        loadClockPiece(piece, group)
        continue
      }
      if (piece.body?.type === 'box') {
        const { size, color } = piece.body
        // Sticker planes identify the exterior edges in the cubie's local coordinates.
        const exterior = piece.stickers.length >= 2 ? new Vector3() : undefined
        if (exterior) {
          for (const sticker of piece.stickers) {
            for (const point of sticker.polygon) exterior.add(vector(point))
          }
          exterior.set(Math.sign(Math.round(exterior.x)), Math.sign(Math.round(exterior.y)), Math.sign(Math.round(exterior.z)))
        }
        const corner = piece.stickers.length === 3 ? exterior : undefined
        const key = corner ? `${size}:${corner.toArray().join(',')}` : String(size)
        let geometry = bodies.get(key)
        if (!geometry) {
          geometry = corner ? outerCornerGeometry(size, corner) : new BoxGeometry(size, size, size)
          bodies.set(key, geometry)
        }
        const body = new Mesh(geometry, material(color))
        group.add(body)
        if (exterior) {
          const topKey = `${size}:${exterior.toArray().join(',')}:top`
          let top = bodies.get(topKey)
          if (!top) {
            top = cubeTopBodyGeometry(size, exterior)
            bodies.set(topKey, top)
          }
          cubeEdgeBodies.set(body, { perspective: geometry, top })
        }
      }
      for (const sticker of piece.stickers) {
        const vertices = sticker.polygon.map(vector)
        if (vertices.length < 3) continue
        const plane = facePlane(sticker, piece)
        const color = squareOneStyle ? squareOneColor(sticker.color) : sticker.color
        if (!plane || sticker.face === 'cut' || sticker.face === 'border' || sticker.face.endsWith('-border')) {
          const geometry = polygonGeometry(vertices)
          plainSurfaces.push(geometry)
          group.add(new Mesh(geometry, material(color)))
          continue
        }
        planes.set(sticker.face, plane)
        let faceMaterial = faceMaterials.get(sticker.face)
        if (!faceMaterial) {
          const key = `face-${sticker.face}`
          faceMaterial = {
            color,
            surface: material(color, 1, squareOneStyle, key),
            overlay: material(color, squareOneStyle ? 0.94 : 0.47, squareOneStyle, key),
          }
          faceMaterials.set(sticker.face, faceMaterial)
        }
        const localNormal = plane.normal.clone().applyQuaternion(rotation.set(
          piece.orientation.x, piece.orientation.y, piece.orientation.z, piece.orientation.w,
        ).invert())
        const rounded = squareOneStyle ? roundedSquareOneSticker(vertices, localNormal) : undefined
        let stickerVertices = rounded?.vertices ?? vertices
        const cubeSize = piece.body?.type === 'box' ? piece.body.size : undefined
        if (cubeSize) {
          const centroid = vertices.reduce((sum, vertex) => sum.add(vertex), new Vector3()).multiplyScalar(1 / vertices.length)
          const polygon = vertices.map(vertex => vertex.clone().lerp(centroid, -0.14))
          stickerVertices = roundedPolygon(polygon, 0.19)
        } else if (roundedStickers) {
          stickerVertices = roundedPolygon(vertices, 0.08)
        }
        const geometry = rounded?.geometry ?? polygonGeometry(stickerVertices)
        const mesh = new Mesh(geometry, faceMaterial.surface)
        // Keep the raised sticker separated from the plastic during slice turns.
        if (squareOneStyle) mesh.position.addScaledVector(localNormal, squareOneClearance)
        group.add(mesh)
        const overlay = new Mesh(geometry.clone(), faceMaterial.overlay)
        // Diagram positions are rewritten per frame, so reuse the outline with a separate buffer.
        const diagramVertices = rounded || cubeSize || roundedStickers ? stickerVertices : roundedPolygon(vertices, 0.08)
        const diagramGeometry = diagramVertices === stickerVertices ? geometry.clone() : polygonGeometry(diagramVertices)
        const diagram = new Mesh(diagramGeometry, faceMaterial.surface)
        const outline = new Mesh(diagramGeometry.clone(), material('#111827'))
        overlay.frustumCulled = false
        diagram.frustumCulled = false
        outline.frustumCulled = false
        overlays.add(overlay, diagram, outline)
        tiles.push({
          owner: group, mesh, overlay, diagram, outline, vertices: stickerVertices, diagramVertices,
          normal: localNormal, middleSlice: squareOneStyle && piece.id.startsWith('square1-middle-'), cubeSize,
        })
      }
    }
    for (const plane of planes.values()) {
      for (const other of planes.values()) {
        if (plane.normal.dot(other.normal) < -0.999) {
          oppositeFaces.set(plane.face, other.face)
          break
        }
      }
    }
    pose(base)
    return [...planes.values()].map(plane => ({ id: plane.face, normal: plane.normal, color: faceMaterials.get(plane.face)!.color }))
  }

  function pose(frame: PlayerModel) {
    const nextPieces = pieces(frame)
    if (clockWheels.size) {
      const { x, y, z, w } = nextPieces.find(piece => piece.id === 'clock-board-rim')!.orientation
      clockBoardInverse.set(x, y, z, w)
      normal.set(0, 0, clockFaceLift).applyQuaternion(clockBoardInverse)
      clockBoardInverse.invert()
    }
    for (const piece of nextPieces) {
      const group = groups.get(piece.id)
      if (!group) continue
      group.position.copy(vector(piece.position))
      const { x, y, z, w } = piece.orientation
      group.quaternion.set(x, y, z, w)
      const side = clockSides.get(piece.id)
      if (side) group.position.addScaledVector(normal, side)
      clockWheels.get(piece.id)?.quaternion.multiplyQuaternions(clockBoardInverse, group.quaternion)
      clockPins.get(piece.id)?.forEach(({ index, highlight, surface, mesh }) => {
        surface.color = clockPinColor(piece.stickers[index]!.color, highlight)
        if (mesh) mesh.material = material(surface.color)
      })
    }
    invalidate()
  }

  function fitOrthographic() {
    if (!model) return
    const span = squareOneStyle ? 3.95
      : diagramTop && !presentation?.hiddenFaceRing
        ? (diagramTop.depth + 0.26) * (diagramTop.depth < 2 ? 1.42 : 1.29)
        : model.cameraDistance * (presentation?.hiddenFaceRing ? 0.275 : 0.34)
    orthographic.left = -span * Math.max(1, aspect)
    orthographic.right = -orthographic.left
    orthographic.top = span / Math.min(1, aspect)
    orthographic.bottom = -orthographic.top
    orthographic.near = model.cameraDistance * 0.5
    orthographic.far = model.cameraDistance * 1.5
    orthographic.updateProjectionMatrix()
  }

  function framePerspective() {
    perspective.zoom = Math.min(1, aspect / 0.95)
    const { clientWidth: width, clientHeight: height } = host
    if (squareOneStyle && width && height) {
      // Leave room below the puzzle for the displaced bottom face.
      perspective.setViewOffset(width, height, 0, height * 0.055, width, height)
    } else {
      perspective.clearViewOffset()
    }
  }

  function fitDiagram() {
    // Measure the visible geometry after placing the two unfolded faces.
    framePerspective()
    perspective.updateMatrixWorld()
    scene.updateMatrixWorld()
    let extent = 0.92
    scene.traverseVisible(object => {
      if (!(object instanceof Mesh)) return
      const position = object.geometry.getAttribute('position')
      for (let i = 0; i < position.count; i++) {
        world.fromBufferAttribute(position, i).applyMatrix4(object.matrixWorld).project(perspective)
        extent = Math.max(extent, Math.abs(world.x), Math.abs(world.y))
      }
    })
    perspective.zoom *= 0.92 / extent
    perspective.updateProjectionMatrix()
  }

  function resize() {
    const { clientWidth: width, clientHeight: height } = host
    if (!width || !height) return
    aspect = width / height
    renderer.setSize(width, height)
    perspective.aspect = aspect
    framePerspective()
    fitOrthographic()
    invalidate()
  }

  function present(next: PuzzlePresentation, resetCamera = false) {
    if (!model) return
    const changedView = resetCamera || presentation?.view !== next.view
    const enteringFixed = next.camera === 'fixed' && presentation?.camera !== 'fixed'
    presentation = next
    diagramTop = next.view === 'top' ? planes.get('U') : undefined
    const top = diagramTop
    const isFlat = isDiagramView(next.view)
    host.dataset.camera = isFlat ? 'fixed' : next.camera
    host.dataset.view = next.view
    puzzle.visible = next.view !== 'top' || Boolean(next.topFromApex || next.showLowerLayers)
    // The lower layers must also leave the four corners clear when viewed from above.
    for (const [body, geometry] of cubeEdgeBodies) body.geometry = next.view === 'top' ? geometry.top : geometry.perspective
    activeCamera = next.view === 'top' ? orthographic : perspective
    if (changedView || enteringFixed) {
      const yaw = next.cameraOrbit ? MathUtils.degToRad(next.cameraOrbit.yaw) : model.cameraOrbit?.yaw ?? 0.67
      const pitch = next.cameraOrbit ? MathUtils.degToRad(next.cameraOrbit.pitch) : model.cameraOrbit?.pitch ?? 0.50
      const direction = new Vector3(Math.sin(yaw) * Math.cos(pitch), Math.sin(pitch), Math.cos(yaw) * Math.cos(pitch))
      const up = new Vector3(...(next.cameraOrbit?.up ?? [0, 1, 0])).normalize()
      if (!up.equals(perspective.up)) {
        controls.dispose()
        perspective.up.copy(up)
        controls = createControls()
      }
      const framing = next.hiddenFaceRing ? 1.61 : next.view === 'diagram' ? 1.57 : squareOneStyle ? 1.73 : 1.48
      const distance = model.cameraDistance * framing * lensDistanceScale
      // Keep depth precision high enough to resolve the inset stickers above their backing.
      perspective.near = distance * 0.15
      perspective.far = distance * 4
      framePerspective()
      controls.minDistance = distance * 0.56
      controls.maxDistance = distance * 2.8
      perspective.position.copy(direction.multiplyScalar(distance))
      perspective.lookAt(0, 0, 0)
      controls.autoRotate = false
      controls.update()
    }
    controls.enabled = !isFlat && next.camera === 'free'
    controls.autoRotate = !isFlat && next.camera === 'spin'
    if (changedView) {
      folds = new Map()
      if (next.topFromApex && next.view === 'top') {
        orthographic.up.set(0, 0, -1)
        orthographic.position.set(0, model.cameraDistance, 0)
        orthographic.lookAt(0, 0, 0)
        fitOrthographic()
      } else if (top) {
        const others = [...planes.values()].filter(plane => plane.face !== top.face)
        const closest = Math.max(...others.map(plane => plane.normal.dot(top.normal)))
        for (const plane of others) {
          if (Math.abs(plane.normal.dot(top.normal) - closest) < 0.02) folds.set(plane.face, unfold(plane, top))
        }
        orthographic.up.set(0, 1, 0)
        if (Math.abs(top.normal.y) > 0.95) orthographic.up.set(0, 0, -1)
        orthographic.position.copy(top.normal).multiplyScalar(model.cameraDistance)
        orthographic.lookAt(0, 0, 0)
        fitOrthographic()
      } else if (next.view === 'diagram') {
        for (const [source, target] of [['L', 'F'], ['B', 'R']] as const) {
          const from = planes.get(source)
          const to = planes.get(target)
          if (from && to) folds.set(source, unfold(from, to))
        }
      }
    }
    invalidate()
  }

  function drawOverlays() {
    if (!model || !presentation) return
    const { view, distances, hidden, foldWidth, hiddenFaceRing, topFromApex, showLowerLayers } = presentation
    const topView = view === 'top'
    const diagram = isDiagramView(view)
    const cubeTop = topView && cubeEdgeBodies.size > 0 ? diagramTop : undefined
    const diagramYaw = new Map<Group, number>()
    if (cubeTop) {
      for (const group of groups.values()) {
        // A turn about the viewing axis keeps one piece axis vertical. Draw its
        // joined stickers in an axis-aligned frame, then rotate them back.
        world.copy(diagramUp).applyQuaternion(rotation.copy(group.quaternion).invert())
        if (Math.max(Math.abs(world.x), Math.abs(world.y), Math.abs(world.z)) < 1 - diagramAlignmentTolerance) continue
        if (Math.abs(world.x) > 0.5) world.set(0, 0, 1)
        else world.set(1, 0, 0)
        world.applyQuaternion(group.quaternion)
        const yaw = Math.atan2(-world.z, world.x)
        const quarterTurn = Math.PI / 2
        diagramYaw.set(group, yaw - Math.round(yaw / quarterTurn) * quarterTurn)
      }
    }
    if (puzzle.visible) {
      for (const group of groups.values()) {
        group.visible = !topView || !showLowerLayers || !diagramTop || group.position.y < diagramTop.depth - 0.67
      }
    }
    const panels = hiddenFaceRing && hidden && !diagram
      ? hiddenRing(planes.values(), perspective, distances, model.cameraDistance)
      : undefined
    for (const tile of tiles) {
      tile.overlay.visible = false
      tile.diagram.visible = false
      tile.outline.visible = false
      if ((!diagram && !hidden) || (topView && topFromApex)) continue
      normal.copy(tile.normal).applyQuaternion(tile.owner.quaternion)
      const mesh = diagram ? tile.diagram : tile.overlay
      const vertices = diagram ? tile.diagramVertices : tile.vertices
      const position = mesh.geometry.getAttribute('position')
      if (topView && squareOneStyle) {
        const isCap = Math.abs(tile.normal.y) > 0.9
        const layer = tile.middleSlice ? Math.sign(normal.z) : tile.owner.position.y >= 0 ? 1 : -1
        if (tile.middleSlice && Math.abs(normal.z) < 0.65) continue
        if (isCap && normal.y * layer < 0.1) continue
        const radialLength = Math.hypot(normal.x, normal.z)
        if (!isCap && radialLength < 0.1) continue
        const baseDepth = tile.normal.dot(vertices.at(-1)!)
        for (const [i, vertex] of vertices.entries()) {
          world.copy(vertex).applyQuaternion(tile.owner.quaternion).add(tile.owner.position)
          const bevel = tile.normal.dot(vertex) - baseDepth
          if (tile.middleSlice) {
            // Display the front and rear slice faces between the two layer diagrams.
            world.z += layer * (0.38 + world.y * 0.19)
          } else if (!isCap) {
            const edgeRadius = (world.x * normal.x + world.z * normal.z) / radialLength
            const depth = MathUtils.clamp((1.05 - layer * world.y) * 0.37 - 0.064, -0.064, 0.24)
            if (edgeRadius > 0.15) {
              world.x *= 1 + depth / edgeRadius
              world.z *= 1 + depth / edgeRadius
            }
          }
          position.setXYZ(i, world.x, (isCap ? 0.07 : 0.035) + bevel, world.z - layer * 1.84)
        }
        position.needsUpdate = true
        mesh.visible = true
        continue
      }
      const yaw = diagramYaw.get(tile.owner)
      const cubeHeight = cubeTop && tile.cubeSize ? cubeTop.depth * Math.SQRT2 + 0.02 : undefined
      const tiltedCubeTile = cubeHeight !== undefined && yaw === undefined
      if (yaw) normal.applyAxisAngle(diagramUp, -yaw)
      let nearest: Plane | undefined
      let best = -Infinity
      for (const plane of planes.values()) {
        const alignment = plane.normal.dot(normal)
        if (alignment > best) {
          best = alignment
          nearest = plane
        }
      }
      if (!nearest) continue
      let fold = folds.get(nearest.face)
      if (topView && fold && best < 0.999 && Math.abs(normal.dot(fold.target.normal) - nearest.normal.dot(fold.target.normal)) < 0.02) {
        // When a layer rotates around the viewing axis, its rim turns with it.
        fold = unfold({ ...nearest, normal }, fold.target)
      }
      const topSticker = tiltedCubeTile
        ? normal.y > diagramAlignmentTolerance ? cubeTop : undefined
        : diagramTop?.face === nearest.face ? diagramTop : undefined
      if (tiltedCubeTile && Math.abs(normal.y) > diagramAlignmentTolerance) fold = undefined
      // A distance also applies to the opposite face when the camera swings around.
      const opposite = oppositeFaces.get(nearest.face)
      const offset = distances.all ?? distances[nearest.face] ?? (opposite ? distances[opposite] : undefined)
      const panel = panels?.get(nearest.face)
      if (diagram) {
        if (!fold && !topSticker) continue
      } else if (panels ? !panel : !offset || nearest.normal.dot(perspective.position) > nearest.depth) continue
      const joinCubeTile = cubeHeight !== undefined && yaw !== undefined && best > 0.9999
      if (topSticker) {
        center.set(0, 0, 0)
        for (const vertex of vertices) center.add(vertex)
        center.multiplyScalar(1 / vertices.length)
        const outline = tile.outline.geometry.getAttribute('position')
        for (const [i, vertex] of vertices.entries()) {
          world.copy(vertex).applyQuaternion(tile.owner.quaternion).add(tile.owner.position)
          position.setXYZ(i, world.x, cubeHeight ?? world.y, world.z)
          world.copy(vertex).sub(center).multiplyScalar(tile.cubeSize ? 1.08 : 1.18).add(center)
            .applyQuaternion(tile.owner.quaternion).add(tile.owner.position).addScaledVector(topSticker.normal, -0.016)
          if (joinCubeTile && tile.cubeSize) {
            if (yaw) world.applyAxisAngle(diagramUp, -yaw)
            roundCubeTopOutline(world, topSticker.depth, tile.cubeSize * cubeTopCornerRadiusRatio)
            if (yaw) world.applyAxisAngle(diagramUp, yaw)
          }
          outline.setXYZ(i, world.x, cubeHeight === undefined ? world.y : cubeHeight - 0.016, world.z)
        }
        outline.needsUpdate = true
        tile.outline.visible = true
        if (joinCubeTile && tile.cubeSize) {
          center.copy(tile.owner.position)
          if (yaw) center.applyAxisAngle(diagramUp, -yaw)
          for (const [i, vertex] of cubeDiagramTop(center, topSticker, tile.cubeSize).entries()) {
            if (yaw) vertex.applyAxisAngle(diagramUp, yaw)
            position.setXYZ(i, vertex.x, cubeHeight, vertex.z)
          }
        }
      } else if (fold) {
        if (topView) {
          center.set(0, 0, 0)
          for (const vertex of vertices) center.add(vertex)
          center.multiplyScalar(1 / vertices.length).applyQuaternion(tile.owner.quaternion).add(tile.owner.position)
          const fromHinge = fold.target.depth - center.dot(fold.target.normal)
          if (fromHinge < -0.02 || fromHinge > (foldWidth ?? 1)) continue
        }
        if (joinCubeTile && tile.cubeSize) {
          center.copy(tile.owner.position)
          if (yaw) center.applyAxisAngle(diagramUp, -yaw)
          for (const [i, vertex] of cubeDiagramRim(center, fold, tile.cubeSize).entries()) {
            if (yaw) vertex.applyAxisAngle(diagramUp, yaw)
            position.setXYZ(i, vertex.x, cubeHeight, vertex.z)
          }
          position.needsUpdate = true
          joinedCubeDiagrams.push(mesh)
          mesh.visible = renderer instanceof WebGLRenderer
          continue
        }
        const tiltedSideTop = tiltedCubeTile
          ? Math.max(...vertices.map(vertex => world.copy(vertex).applyQuaternion(tile.owner.quaternion).add(tile.owner.position).y))
          : undefined
        for (const [i, vertex] of vertices.entries()) {
          world.copy(vertex).applyQuaternion(tile.owner.quaternion).add(tile.owner.position)
          if (tiltedSideTop !== undefined && cubeHeight !== undefined && tile.cubeSize) {
            // Keep the side strip attached to the rotating layer's silhouette.
            const outward = world.dot(fold.acrossHinge)
            const depth = MathUtils.clamp((tiltedSideTop - world.y) / tile.cubeSize, 0, 1)
            const rim = tile.cubeSize * 0.32 * depth
            world.addScaledVector(fold.acrossHinge, fold.hingeRadius + rim - outward)
            position.setXYZ(i, world.x, cubeHeight - 0.008, world.z)
            continue
          }
          world.sub(fold.hinge).applyQuaternion(fold.rotation).add(fold.hinge)
          if (topView) {
            // Compress the upper side row into an attached rim, mitered at the corners.
            const outward = world.dot(fold.acrossHinge) - fold.hingeRadius
            const rim = hiddenFaceRing ? outward * 0.5 - 0.045 : outward * 0.36 - 0.05
            world.addScaledVector(fold.acrossHinge, -outward)
            world.x *= 1 + rim / fold.hingeRadius
            world.z *= 1 + rim / fold.hingeRadius
            const tangent = normal.crossVectors(fold.target.normal, fold.acrossHinge)
            const across = world.dot(tangent)
            const halfWidth = (fold.hingeRadius + rim) * Math.tan(Math.PI / folds.size) - 0.006
            world.addScaledVector(tangent, MathUtils.clamp(across, -halfWidth, halfWidth) - across)
          } else {
            world.addScaledVector(fold.acrossHinge, 0.09)
          }
          world.addScaledVector(fold.target.normal, 0.02)
          position.setXYZ(i, world.x, cubeHeight === undefined ? world.y : cubeHeight - 0.008, world.z)
        }
      } else {
        const distance = (offset ?? 0) * model.cameraDistance / 285
        const stickerDepth = tile.normal.dot(tile.vertices.at(-1)!)
        for (const [i, vertex] of tile.vertices.entries()) {
          world.copy(vertex).applyQuaternion(tile.owner.quaternion).add(tile.owner.position)
          if (panel) {
            world.sub(panel.center).applyQuaternion(panel.rotation).add(panel.center).add(panel.translation)
          } else if (squareOneStyle) {
            // Place all three layers on the same hidden-face plane, keeping the rounded bevel.
            const bevel = tile.normal.dot(vertex) - stickerDepth
            world.addScaledVector(nearest.normal, nearest.depth + distance + bevel - nearest.normal.dot(world))
          } else {
            world.addScaledVector(normal, distance)
          }
          position.setXYZ(i, world.x, world.y, world.z)
        }
      }
      position.needsUpdate = true
      if (cubeHeight !== undefined) joinedCubeDiagrams.push(mesh)
      mesh.visible = cubeHeight === undefined || renderer instanceof WebGLRenderer
    }
  }

  function tick(now: number) {
    raf = 0
    if (controls.autoRotate) controls.update(last ? Math.min(0.05, (now - last) / 1000) : 1 / 60)
    last = controls.autoRotate ? now : 0
    if (frameRequested || controls.autoRotate) {
      frameRequested = false
      render()
    }
    if (controls.autoRotate && !raf) raf = requestAnimationFrame(tick)
  }

  function render() {
    joinedCubeDiagrams.length = 0
    drawOverlays()
    if (presentation?.view === 'diagram') fitDiagram()
    renderer.render(scene, activeCamera)
    if (renderer instanceof SVGRenderer) {
      const svg = renderer.domElement as unknown as SVGSVGElement
      svg.style.removeProperty('background-color')
      if (clockSurfaces.length) {
        const board = groups.get('clock-board-rim')!
        const boardNormal = normal.set(0, 0, 1).applyQuaternion(board.quaternion)
        paintClockSurfaces(svg, activeCamera, boardNormal, clockSurfaces)
      }
      const { width, height } = svg.viewBox.baseVal
      // Paint each flat sticker as one path so SVG antialiasing cannot reveal triangle seams.
      for (const tile of joinedCubeDiagrams) {
        if (!tile.material.visible) continue
        const vertices = tile.geometry.getAttribute('position')
        const points = Array.from({ length: vertices.count }, (_, i) => {
          world.fromBufferAttribute(vertices, i).project(activeCamera)
          return `${world.x * width / 2},${-world.y * height / 2}`
        })
        const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
        const color = tile.material.color.getStyle()
        path.setAttribute('d', `M${points.join('L')}Z`)
        path.setAttribute('fill', color)
        path.setAttribute('stroke', color)
        path.setAttribute('stroke-width', '0.5')
        path.setAttribute('stroke-linejoin', 'round')
        svg.append(path)
      }
    }
  }

  function svgFile(element: SVGElement, size: { width: number, height: number }) {
    const svg = element.cloneNode(true) as SVGElement
    svg.style.removeProperty('background-color')
    svg.setAttribute('width', String(size.width))
    svg.setAttribute('height', String(size.height))
    return new Blob([new XMLSerializer().serializeToString(svg)], { type: 'image/svg+xml' })
  }

  async function paintTo(output: CanvasRenderingContext2D, background?: string) {
    const { width, height } = output.canvas
    const { clientWidth, clientHeight } = host
    const scale = Math.min(width / clientWidth, height / clientHeight)
    const fitted = { width: Math.round(clientWidth * scale), height: Math.round(clientHeight * scale) }
    const x = Math.floor((width - fitted.width) / 2)
    const y = Math.floor((height - fitted.height) / 2)
    function drawFrame(source: CanvasImageSource) {
      output.clearRect(0, 0, width, height)
      if (background) {
        output.fillStyle = background
        output.fillRect(0, 0, width, height)
      }
      output.drawImage(source, x, y, fitted.width, fitted.height)
    }
    if (renderer instanceof WebGLRenderer) {
      const pixelRatio = renderer.getPixelRatio()
      if (scale !== pixelRatio) renderer.setPixelRatio(scale)
      try {
        render()
        drawFrame(renderer.domElement)
      } finally {
        if (scale !== pixelRatio) {
          renderer.setPixelRatio(pixelRatio)
          invalidate()
        }
      }
      return
    }
    render()
    const url = URL.createObjectURL(svgFile(renderer.domElement, fitted))
    try {
      const image = new Image()
      image.src = url
      await image.decode()
      drawFrame(image)
    } finally {
      URL.revokeObjectURL(url)
    }
  }

  function invalidate() {
    frameRequested = true
    if (!raf) raf = requestAnimationFrame(tick)
  }

  const observer = new ResizeObserver(resize)
  observer.observe(host)
  resize()

  return {
    load, pose, present, paintTo, setFaceAppearance,
    perspectivePosition: () => perspective.position.clone(),
    setPerspectivePosition({ x, y, z }: CameraPosition) {
      const distance = Math.hypot(x, y, z)
      if (!Number.isFinite(distance) || distance === 0) return
      const radius = MathUtils.clamp(distance, controls.minDistance, controls.maxDistance)
      perspective.position.set(x / distance * radius, y / distance * radius, z / distance * radius)
      controls.update()
    },
    dispose() {
      cancelAnimationFrame(raf)
      observer.disconnect()
      controls.dispose()
      releaseModel()
      if (renderer instanceof WebGLRenderer) renderer.dispose()
      renderer.domElement.remove()
    },
  }
}
