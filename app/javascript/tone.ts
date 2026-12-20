import { useEffect, useState } from 'react'

const SIDE = 16
const DARKEST = 0.22
const BRIGHTEST = 0.42

export const PLAIN = 'rgb(56 56 56)'

export function toneOfPixels(pixels: ArrayLike<number>) {
  const total = [0, 0, 0]

  for (let start = 0; start < pixels.length; start += 4) {
    const color = [0, 1, 2].map((part) => pixels[start + part] / 255)
    const weight = 0.05 + Math.max(...color) - Math.min(...color)
    for (const part of [0, 1, 2]) total[part] += color[part] * weight
    total[3] = (total[3] ?? 0) + weight
  }

  const mixed = total.slice(0, 3).map((part) => part / (total[3] || 1))
  const brightest = Math.max(...mixed)
  if (brightest === 0) return PLAIN

  const kept = Math.min(Math.max(brightest, DARKEST), BRIGHTEST)
  return `rgb(${mixed.map((part) => Math.round((part * kept * 255) / brightest)).join(' ')})`
}

export function useTone(url: string | null) {
  const [tone, setTone] = useState(PLAIN)

  useEffect(() => {
    setTone(PLAIN)
    if (!url) return

    const image = new Image()
    image.onload = () => {
      const canvas = document.createElement('canvas')
      canvas.width = SIDE
      canvas.height = SIDE
      const brush = canvas.getContext('2d')
      if (!brush) return
      try {
        brush.drawImage(image, 0, 0, SIDE, SIDE)
        setTone(toneOfPixels(brush.getImageData(0, 0, SIDE, SIDE).data))
      } catch {
        setTone(PLAIN)
      }
    }
    image.src = url

    return () => {
      image.onload = null
    }
  }, [url])

  return tone
}
