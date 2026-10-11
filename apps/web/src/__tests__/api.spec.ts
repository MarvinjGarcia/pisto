import { afterEach, describe, it, expect, vi } from 'vitest'
import { apiRequest } from '../lib/api'
import { pendingWrites } from '../lib/pendingWrites'
vi.mock('../lib/supabase', () => ({
  requireSupabase: () => ({
    auth: {
      getSession: async () => ({ data: { session: { access_token: 'test-token' } }, error: null }),
    },
  }),
}))
describe('API requests', () => {
  it('tracks in-flight writes until completion and clears failures without tracking reads', async () => {
    let finish!: (response: Response) => void
    const fetchMock = vi.fn<typeof fetch>().mockImplementationOnce(
      () =>
        new Promise<Response>((resolve) => {
          finish = resolve
        }),
    )
    vi.stubGlobal('fetch', fetchMock)
    const request = apiRequest('/workspaces', { method: 'POST', body: '{}' })
    expect(pendingWrites.value).toBe(1)
    await Promise.resolve()
    finish(new Response('{}', { status: 200 }))
    await request
    expect(pendingWrites.value).toBe(0)
    fetchMock.mockRejectedValue(new TypeError('Disconnected'))
    await expect(apiRequest('/workspaces', { method: 'POST', body: '{}' })).rejects.toThrow(
      'No pudimos confirmar',
    )
    expect(pendingWrites.value).toBe(0)
    fetchMock.mockResolvedValue(new Response('{}', { status: 200 }))
    const read = apiRequest('/me')
    expect(pendingWrites.value).toBe(0)
    await read
  })
  it('retries a transient read but never repeats a write', async () => {
    const fetchMock = vi
      .fn<typeof fetch>()
      .mockResolvedValueOnce(new Response('{}', { status: 503 }))
      .mockResolvedValueOnce(new Response('{}', { status: 200 }))
    vi.stubGlobal('fetch', fetchMock)
    await apiRequest('/me')
    expect(fetchMock).toHaveBeenCalledTimes(2)
    fetchMock.mockClear().mockRejectedValue(new TypeError('Failed to fetch'))
    await expect(apiRequest('/transactions', { method: 'POST', body: '{}' })).rejects.toThrow(
      'No pudimos confirmar',
    )
    expect(fetchMock).toHaveBeenCalledTimes(1)
  })
  it('does not retry authentication failures or cancelled reads', async () => {
    const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(new Response('{}', { status: 401 }))
    vi.stubGlobal('fetch', fetchMock)
    await expect(apiRequest('/me')).rejects.toThrow('Tu sesión')
    expect(fetchMock).toHaveBeenCalledTimes(1)
    fetchMock.mockClear().mockRejectedValue(new DOMException('Cancelled', 'AbortError'))
    const controller = new AbortController()
    controller.abort()
    await expect(apiRequest('/me', { signal: controller.signal })).rejects.toThrow('Cancelled')
    expect(fetchMock).toHaveBeenCalledTimes(1)
  })
  afterEach(() => {
    vi.unstubAllGlobals()
    vi.useRealTimers()
  })
  it('bounds read retries to 90 seconds', async () => {
    vi.useFakeTimers()
    const fetchMock = vi.fn<typeof fetch>().mockImplementation(
      (_url, options) =>
        new Promise((_resolve, reject) => {
          options?.signal?.addEventListener(
            'abort',
            () => reject(new DOMException('Timeout', 'AbortError')),
            { once: true },
          )
        }),
    )
    vi.stubGlobal('fetch', fetchMock)
    const result = apiRequest('/me').catch((error: unknown) => error)
    await vi.advanceTimersByTimeAsync(90_000)
    expect(await result).toEqual(
      expect.objectContaining({ message: expect.stringContaining('No pudimos conectar') }),
    )
    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(vi.getTimerCount()).toBe(0)
  })
  it('does not send an empty JSON body on cancellation', async () => {
    const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(new Response('{}', { status: 200 }))
    vi.stubGlobal('fetch', fetchMock)
    await apiRequest('/workspaces/test/transactions/test/cancel', { method: 'POST' })
    const options = fetchMock.mock.calls[0]![1]!
    const headers = new Headers(options.headers)
    expect(headers.has('Content-Type')).toBe(false)
    expect(headers.get('Authorization')).toBe('Bearer test-token')
  })
  it('adds JSON content type for payloads and preserves caller headers', async () => {
    const fetchMock = vi.fn<typeof fetch>().mockResolvedValue(new Response('{}', { status: 200 }))
    vi.stubGlobal('fetch', fetchMock)
    await apiRequest('/workspaces/test/transactions', {
      method: 'POST',
      body: '{}',
      headers: new Headers({ 'X-Test': 'value' }),
    })
    const headers = new Headers(fetchMock.mock.calls[0]![1]!.headers)
    expect(headers.get('Content-Type')).toBe('application/json')
    expect(headers.get('X-Test')).toBe('value')
  })
})
