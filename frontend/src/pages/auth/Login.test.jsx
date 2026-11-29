import { describe, it, expect, vi, beforeEach } from 'vitest'
import { render, screen, fireEvent, waitFor } from '@testing-library/react'
import { MemoryRouter, Routes, Route } from 'react-router-dom'
import Login from './Login'
import axiosInstance from '../../api/axiosInstance'
import { useAuth } from '../../context/AuthContext'

// no real backend: the API call and the auth context are replaced with mocks
vi.mock('../../api/axiosInstance', () => ({ default: { post: vi.fn() } }))
vi.mock('../../context/AuthContext', () => ({ useAuth: vi.fn() }))

const login = vi.fn()

const renderLogin = () =>
  render(
    <MemoryRouter initialEntries={['/login']}>
      <Routes>
        <Route path="/login" element={<Login />} />
        <Route path="/dashboard" element={<p>Dashboard page</p>} />
        <Route path="/change-password" element={<p>Change password page</p>} />
      </Routes>
    </MemoryRouter>
  )

const submit = (email, password) => {
  fireEvent.change(screen.getByPlaceholderText('you@company.com'), { target: { value: email } })
  fireEvent.change(screen.getByPlaceholderText('Enter your password'), { target: { value: password } })
  fireEvent.submit(screen.getByPlaceholderText('Enter your password').closest('form'))
}

describe('Login page', () => {
  beforeEach(() => {
    vi.clearAllMocks()
    useAuth.mockReturnValue({ login })
  })

  it('posts email + password, saves the session and opens the dashboard', async () => {
    const employee = { id: 1, role: 'admin', is_password_changed: true }
    axiosInstance.post.mockResolvedValue({ data: { token: 'jwt-1', data: employee } })

    renderLogin()
    submit('admin@ems.local', 'secret-123')

    expect(await screen.findByText('Dashboard page')).toBeInTheDocument()
    expect(axiosInstance.post).toHaveBeenCalledWith('/auth/login', { email: 'admin@ems.local', password: 'secret-123' })
    expect(login).toHaveBeenCalledWith(employee, 'jwt-1')
  })

  it('sends a first-time user to change their password', async () => {
    axiosInstance.post.mockResolvedValue({ data: { token: 'jwt-2', data: { is_password_changed: false } } })
    renderLogin()
    submit('new@ems.local', 'temp-pass')
    expect(await screen.findByText('Change password page')).toBeInTheDocument()
  })

  it('shows the error message from the API and stays on the page', async () => {
    axiosInstance.post.mockRejectedValue({ response: { data: { message: 'Invalid email or password' } } })
    renderLogin()
    submit('admin@ems.local', 'wrong')
    expect(await screen.findByText('Invalid email or password')).toBeInTheDocument()
    expect(login).not.toHaveBeenCalled()
  })

  it('shows a generic message when the API is unreachable', async () => {
    axiosInstance.post.mockRejectedValue(new Error('Network Error'))
    renderLogin()
    submit('admin@ems.local', 'x')
    await waitFor(() => expect(screen.getByText('Login failed. Please try again.')).toBeInTheDocument())
  })
})
