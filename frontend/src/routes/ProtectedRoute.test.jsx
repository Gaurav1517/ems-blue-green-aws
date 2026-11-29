import { describe, it, expect, vi } from 'vitest'
import { render, screen } from '@testing-library/react'
import { MemoryRouter, Routes, Route } from 'react-router-dom'
import ProtectedRoute from './ProtectedRoute'
import { useAuth } from '../context/AuthContext'

// replace the real auth context so each test can choose who is logged in
vi.mock('../context/AuthContext', () => ({ useAuth: vi.fn() }))

const renderAt = (roles) =>
  render(
    <MemoryRouter initialEntries={['/employees']}>
      <Routes>
        <Route path="/login" element={<p>Login page</p>} />
        <Route path="/dashboard" element={<p>Dashboard page</p>} />
        <Route
          path="/employees"
          element={<ProtectedRoute roles={roles}><p>Employee list</p></ProtectedRoute>}
        />
      </Routes>
    </MemoryRouter>
  )

describe('ProtectedRoute', () => {
  it('sends a logged-out visitor to /login', () => {
    useAuth.mockReturnValue({ employee: null, loading: false })
    renderAt(['admin'])
    expect(screen.getByText('Login page')).toBeInTheDocument()
  })

  it('sends a logged-in user with the wrong role to /dashboard', () => {
    useAuth.mockReturnValue({ employee: { role: 'employee' }, loading: false })
    renderAt(['admin', 'hr'])
    expect(screen.getByText('Dashboard page')).toBeInTheDocument()
  })

  it('shows the page to an allowed role', () => {
    useAuth.mockReturnValue({ employee: { role: 'hr' }, loading: false })
    renderAt(['admin', 'hr'])
    expect(screen.getByText('Employee list')).toBeInTheDocument()
  })

  it('shows the page to any logged-in user when no roles are required', () => {
    useAuth.mockReturnValue({ employee: { role: 'employee' }, loading: false })
    renderAt(undefined)
    expect(screen.getByText('Employee list')).toBeInTheDocument()
  })

  it('renders nothing while auth is still loading', () => {
    useAuth.mockReturnValue({ employee: null, loading: true })
    const { container } = renderAt(['admin'])
    expect(container).toBeEmptyDOMElement()
  })
})
