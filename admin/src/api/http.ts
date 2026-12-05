import axios, { AxiosError, type AxiosRequestConfig } from 'axios'
import { ElMessage } from 'element-plus'
import { tenantStore } from '@/utils/tenant'
import { tokenStore } from '@/utils/token'

export interface ApiResp<T> {
  code: number
  message: string
  data: T
}

export interface Page<T> {
  items: T[]
  total: number
  page: number
  size: number
}

const http = axios.create({ baseURL: '/api/v1', timeout: 20000 })

http.interceptors.request.use((config) => {
  const token = tokenStore.access
  if (token) config.headers.Authorization = `Bearer ${token}`
  const tenant = tenantStore.id
  if (tenant) config.headers['X-Tenant'] = String(tenant) // 当前学校
  return config
})

// access token 过期时用 refresh token 换新，并发请求共用同一次刷新
let refreshing: Promise<boolean> | null = null
async function tryRefresh(): Promise<boolean> {
  const refresh = tokenStore.refresh
  if (!refresh) return false
  refreshing ??= axios
    .post<ApiResp<{ access_token: string; refresh_token: string }>>('/api/v1/auth/refresh', {
      refresh_token: refresh,
    })
    .then((r) => {
      tokenStore.set(r.data.data.access_token, r.data.data.refresh_token)
      return true
    })
    .catch(() => false)
    .finally(() => {
      refreshing = null
    })
  return refreshing
}

function toLogin() {
  tokenStore.clear()
  if (location.pathname !== '/login') {
    location.href = `/login?redirect=${encodeURIComponent(location.pathname + location.search)}`
  }
}

http.interceptors.response.use(
  (resp) => resp,
  async (error: AxiosError<ApiResp<unknown>>) => {
    const status = error.response?.status
    const body = error.response?.data
    const cfg = error.config as AxiosRequestConfig & { _retried?: boolean }
    if (status === 401 && cfg && !cfg._retried && !cfg.url?.includes('/auth/')) {
      cfg._retried = true
      if (await tryRefresh()) return http(cfg)
      toLogin()
      return Promise.reject(error)
    }
    if (status === 401 && !cfg?.url?.includes('/auth/login')) {
      toLogin()
    }
    ElMessage.error(body?.message || error.message || '请求失败')
    return Promise.reject(error)
  },
)

/** 发送请求并直接返回 data 字段 */
export async function request<T>(config: AxiosRequestConfig): Promise<T> {
  const r = await http.request<ApiResp<T>>(config)
  return r.data.data
}

export const get = <T>(url: string, params?: object) => request<T>({ url, method: 'get', params })
export const post = <T>(url: string, data?: object) => request<T>({ url, method: 'post', data })
export const put = <T>(url: string, data?: object) => request<T>({ url, method: 'put', data })
export const patch = <T>(url: string, data?: object) => request<T>({ url, method: 'patch', data })
export const del = <T>(url: string) => request<T>({ url, method: 'delete' })

/** 把文件直传到对象存储的预签名地址（不带登录头） */
export async function putToStorage(
  url: string,
  file: Blob,
  headers: Record<string, string>,
  onProgress?: (percent: number) => void,
): Promise<void> {
  await axios.put(url, file, {
    headers,
    timeout: 0,
    onUploadProgress: (e) => onProgress?.(e.total ? Math.round((e.loaded / e.total) * 100) : 0),
  })
}

/** 下载后端生成的文件（带登录头），用浏览器保存 */
export async function downloadFile(url: string, filename: string, params?: object): Promise<void> {
  const r = await http.get<Blob>(url, { params, responseType: 'blob' })
  const href = URL.createObjectURL(r.data)
  const a = document.createElement('a')
  a.href = href
  a.download = filename
  a.click()
  setTimeout(() => URL.revokeObjectURL(href), 1000)
}

/** 上传表单（文件 + 字段） */
export const postForm = <T>(url: string, form: FormData) =>
  request<T>({ url, method: 'post', data: form, timeout: 120000 })
