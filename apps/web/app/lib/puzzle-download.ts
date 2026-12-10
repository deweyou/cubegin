export function downloadFile(file: Blob, filename: string) {
  const url = URL.createObjectURL(file)
  const link = document.createElement('a')
  link.href = url
  link.download = filename
  link.click()
  window.setTimeout(() => URL.revokeObjectURL(url), 1000)
}

export function downloadCanvas(width: number, height: number) {
  const canvas = document.createElement('canvas')
  canvas.width = width
  canvas.height = height
  const context = canvas.getContext('2d')
  if (!context) throw new Error('Could not create a canvas for export.')
  return context
}

export async function encodePng(canvas: HTMLCanvasElement) {
  const file = await new Promise<Blob | null>(resolve => canvas.toBlob(resolve, 'image/png'))
  if (!file) throw new Error('Could not encode the PNG image.')
  return file
}

export function canRecordPuzzle() {
  return typeof MediaRecorder !== 'undefined' && typeof HTMLCanvasElement.prototype.captureStream === 'function'
}

export async function recordPuzzle(
  canvas: HTMLCanvasElement,
  duration: number,
  paint: (time: number) => Promise<void>,
  signal: AbortSignal,
) {
  const fps = 30
  const frameInterval = 1000 / fps
  const mimeType = ['video/mp4;codecs=avc1.420034', 'video/webm;codecs=vp8', 'video/mp4', 'video/webm']
    .find(type => MediaRecorder.isTypeSupported(type))
  const stream = canvas.captureStream(fps)
  try {
    const recorder = new MediaRecorder(stream, { mimeType, videoBitsPerSecond: 4_000_000 })
    const chunks: Blob[] = []
    const result = new Promise<Blob | undefined>(resolve => {
      recorder.ondataavailable = event => {
        if (event.data.size) chunks.push(event.data)
      }
      recorder.onerror = () => resolve(undefined)
      recorder.onstop = () => resolve(chunks.length ? new Blob(chunks, { type: recorder.mimeType }) : undefined)
    })

    recorder.start(1000)
    try {
      // Keep the last pose visible briefly before ending the recording.
      const frameCount = Math.ceil(duration / frameInterval) + 6
      for (let frame = 0; frame <= frameCount; frame++) {
        signal.throwIfAborted()
        if (recorder.state !== 'recording') throw new Error('Video recording stopped unexpectedly.')
        const started = performance.now()
        await paint(Math.min(duration, frame * frameInterval))
        await new Promise(resolve => window.setTimeout(resolve, Math.max(0, frameInterval - (performance.now() - started))))
      }
    } finally {
      if (recorder.state !== 'inactive') recorder.stop()
    }
    const file = await result
    signal.throwIfAborted()
    if (!file) throw new Error('Could not encode the video.')
    return { file, extension: file.type.startsWith('video/mp4') ? 'mp4' : 'webm' }
  } finally {
    for (const track of stream.getTracks()) track.stop()
  }
}
