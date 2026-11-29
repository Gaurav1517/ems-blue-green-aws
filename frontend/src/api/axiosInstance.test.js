import { describe, it, expect } from 'vitest'
import axiosInstance from './axiosInstance'

// the interceptors registered in axiosInstance.js
const requestInterceptor = axiosInstance.interceptors.request.handlers[0]
const responseInterceptor = axiosInstance.interceptors.response.handlers[0]

describe('axiosInstance', () => {
  it('calls the API on the same domain under /api (CloudFront /api/* -> ALB)', () => {
    expect(axiosInstance.defaults.baseURL).toBe('/api')
  })

  it('adds the saved JWT as a Bearer token', () => {
    localStorage.setItem('token', 'abc123')
    const config = requestInterceptor.fulfilled({ headers: {} })
    expect(config.headers.Authorization).toBe('Bearer abc123')
  })

  it('sends no Authorization header when logged out', () => {
    const config = requestInterceptor.fulfilled({ headers: {} })
    expect(config.headers.Authorization).toBeUndefined()
  })

  // (the redirect to /login itself can't be checked: jsdom does not navigate)
  it('on 401 clears the saved session', async () => {
    localStorage.setItem('token', 'expired')
    localStorage.setItem('employee', '{"role":"admin"}')
    const error = { response: { status: 401 } }
    await expect(responseInterceptor.rejected(error)).rejects.toBe(error)
    expect(localStorage.getItem('token')).toBeNull()
    expect(localStorage.getItem('employee')).toBeNull()
  })

  it('keeps the session for other errors (e.g. 500)', async () => {
    localStorage.setItem('token', 'still-valid')
    const error = { response: { status: 500 } }
    await expect(responseInterceptor.rejected(error)).rejects.toBe(error)
    expect(localStorage.getItem('token')).toBe('still-valid')
  })
})
