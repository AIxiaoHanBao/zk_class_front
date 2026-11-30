import { del, get, post, put, type Page } from './http'
import type {
  BalanceRow,
  CostRow,
  MeInfo,
  MenuNode,
  OperLogRow,
  PlanRow,
  PostRow,
  RoleRow,
  UserRow,
} from './types'

interface Tokens {
  access_token: string
  refresh_token: string
}

export const authApi = {
  login: (username: string, password: string) => post<Tokens>('/auth/login', { username, password }),
  me: () => get<MeInfo>('/auth/me', { client: 'admin' }),
  changePassword: (old_password: string, new_password: string) =>
    post<Tokens>('/auth/change-password', { old_password, new_password }),
}

export const userApi = {
  list: (params: object) => get<Page<UserRow>>('/system/users', params),
  create: (data: object) => post<UserRow>('/system/users', data),
  update: (id: number, data: object) => put<UserRow>(`/system/users/${id}`, data),
  remove: (id: number) => del(`/system/users/${id}`),
  resetPassword: (id: number, password: string) => post(`/system/users/${id}/reset-password`, { password }),
}

export const roleApi = {
  list: () => get<RoleRow[]>('/system/roles'),
  menuIds: (id: number) => get<number[]>(`/system/roles/${id}/menu-ids`),
  create: (data: object) => post<RoleRow>('/system/roles', data),
  update: (id: number, data: object) => put<RoleRow>(`/system/roles/${id}`, data),
  remove: (id: number) => del(`/system/roles/${id}`),
}

export const menuApi = {
  tree: (client?: 'admin' | 'app') => get<MenuNode[]>('/system/menus', client ? { client } : undefined),
  create: (data: object) => post<MenuNode>('/system/menus', data),
  update: (id: number, data: object) => put<MenuNode>(`/system/menus/${id}`, data),
  remove: (id: number) => del(`/system/menus/${id}`),
}

export const postApi = {
  list: () => get<PostRow[]>('/system/posts'),
  create: (data: object) => post<PostRow>('/system/posts', data),
  update: (id: number, data: object) => put<PostRow>(`/system/posts/${id}`, data),
  remove: (id: number) => del(`/system/posts/${id}`),
}

export const logApi = {
  list: (params: object) => get<Page<OperLogRow>>('/system/oper-logs', params),
}

export const billingApi = {
  plans: () => get<PlanRow[]>('/system/plans'),
  updatePlan: (id: number, data: object) => put<PlanRow>(`/system/plans/${id}`, data),
  costs: () => get<CostRow[]>('/system/ai-quota/costs'),
  updateCost: (id: number, points: number) => put<CostRow>(`/system/ai-quota/costs/${id}`, { points }),
  balances: (params: object) => get<Page<BalanceRow>>('/system/ai-quota/balances', params),
  adjust: (userId: number, delta: number, reason: string) =>
    post(`/system/ai-quota/${userId}/adjust`, { delta, reason }),
}
