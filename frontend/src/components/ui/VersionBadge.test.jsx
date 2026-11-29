import { describe, it, expect, afterEach, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import VersionBadge from './VersionBadge'

describe('VersionBadge', () => {
  afterEach(() => vi.unstubAllEnvs())

  it('shows version and color from the build (what the pipeline sets)', () => {
    vi.stubEnv('VITE_APP_VERSION', 'v3')
    vi.stubEnv('VITE_APP_COLOR', 'green')
    render(<VersionBadge />)
    const badge = screen.getByTitle('Frontend release')
    expect(badge).toHaveTextContent('v3 · green')
    expect(badge).toHaveClass('bg-green-600')
  })

  it('uses blue styling for the blue color', () => {
    vi.stubEnv('VITE_APP_VERSION', 'v4')
    vi.stubEnv('VITE_APP_COLOR', 'blue')
    render(<VersionBadge />)
    expect(screen.getByTitle('Frontend release')).toHaveClass('bg-blue-600')
  })

  it('falls back to "dev" in grey when nothing is set (local npm run dev)', () => {
    vi.stubEnv('VITE_APP_VERSION', '')
    vi.stubEnv('VITE_APP_COLOR', '')
    render(<VersionBadge />)
    const badge = screen.getByTitle('Frontend release')
    expect(badge).toHaveTextContent(/^dev$/)
    expect(badge).toHaveClass('bg-gray-500')
  })
})
