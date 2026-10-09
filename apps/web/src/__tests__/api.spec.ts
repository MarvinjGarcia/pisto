import { afterEach, describe, it, expect, vi } from 'vitest'
import { apiRequest } from '../lib/api'
vi.mock('../lib/supabase', () => ({
  requireSupabase: () => ({
    auth: {
      getSession: async () => ({ data: { session: { access_token: 'test-token' } }, error: null }),
    },
  }),
}))
describe('API requests', () => {
  afterEach(() => vi.unstubAllGlobals())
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
