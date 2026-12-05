import { del, downloadFile, get, patch, post, postForm, put, putToStorage, request, type Page } from './http'
import type {
  Brief,
  SchoolPool,
  TenantRow,
  AiTaskRow,
  AiTaskSummary,
  CalendarDay,
  CalendarOverride,
  CampaignRow,
  ReminderTemplates,
  ClassDetail,
  ClassReport,
  AgreementSetting,
  ClassRow,
  Dashboard,
  PushRow,
  PushStats,
  RecoConfig,
  UserProfileData,
  MemberDetail,
  RedeemBatch,
  RedeemCodeRow,
  RedeemCreated,
  AiSetting,
  AiTestResult,
  BalanceRow,
  ImportResult,
  CostRow,
  CourseDetail,
  CourseFile,
  CourseItemNode,
  CourseRow,
  MeInfo,
  MenuNode,
  OperLogRow,
  PlanRow,
  PostRow,
  RoleRow,
  UploadTicket,
  UserCourseRow,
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
  assignableRoles: () => get<Brief[]>('/system/users/assignable-roles'),
  addExisting: (data: { username: string; role_ids: number[]; remark: string }) =>
    post<UserRow>('/system/users/add-existing', data),
  importTemplate: () => downloadFile('/system/users/import-template', '账号导入模板.xlsx'),
  /** dryRun = true 只检查不导入 */
  importExcel: (file: File, defaultPassword: string, dryRun: boolean) => {
    const form = new FormData()
    form.append('file', file)
    form.append('default_password', defaultPassword)
    form.append('dry_run', String(dryRun))
    return postForm<ImportResult>('/system/users/import', form)
  },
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
  pool: () => get<SchoolPool | null>('/system/ai-quota/pool'),
}

export const redeemApi = {
  batches: (params: object) => get<Page<RedeemBatch>>('/system/redeem-codes/batches', params),
  codes: (params: object) => get<Page<RedeemCodeRow>>('/system/redeem-codes', params),
  create: (data: object) => post<RedeemCreated>('/system/redeem-codes', data),
  voidBatch: (batch_id: string) => post<{ voided: number }>('/system/redeem-codes/void', { batch_id }),
  voidCodes: (ids: number[]) => post<{ voided: number }>('/system/redeem-codes/void', { ids }),
  grant: (data: { username: string; plan_id: number; days: number }) =>
    post<{ username: string; plan: string; expires_at: string | null }>('/system/members/grant', data),
  member: (username: string) => get<MemberDetail>(`/system/members/${encodeURIComponent(username)}`),
  extendGrace: (username: string, days: number) =>
    post<{ purge_at: string }>('/system/members/extend-grace', { username, days }),
}

export const courseApi = {
  list: (params: object) => get<Page<CourseRow>>('/system/courses', params),
  detail: (id: number) => get<CourseDetail>(`/system/courses/${id}`),
  create: (data: object) => post<CourseRow>('/system/courses', data),
  update: (id: number, data: object) => patch<CourseRow>(`/system/courses/${id}`, data),
  remove: (id: number) => del(`/system/courses/${id}`),
  addItem: (id: number, data: object) => post<CourseItemNode>(`/system/courses/${id}/items`, data),
  updateItem: (id: number, itemId: number, data: object) =>
    patch<CourseItemNode>(`/system/courses/${id}/items/${itemId}`, data),
  removeItem: (id: number, itemId: number) => del(`/system/courses/${id}/items/${itemId}`),
  reorder: (id: number, order: { id: number; parent_id: number | null; sort: number }[]) =>
    request<CourseItemNode[]>({ url: `/system/courses/${id}/items/order`, method: 'put', data: order }),
  fileUrl: (id: number, itemId: number) => get<{ url: string }>(`/system/courses/${id}/items/${itemId}/file`),
  /** 申请地址 → 直传 → 确认，返回文件信息（系统课程文件不计入任何人的配额） */
  async upload(file: File, mime: string, onProgress?: (p: number) => void): Promise<CourseFile> {
    const t = await post<UploadTicket>('/system/courses/upload', { filename: file.name, size: file.size, mime })
    await putToStorage(t.upload_url, file, t.headers, onProgress)
    return post<CourseFile>(`/system/courses/upload/${t.file_id}/complete`)
  },
}

export const aiSettingApi = {
  list: () => get<AiSetting[]>('/system/ai-settings'),
  save: (cap: string, data: object) => put<AiSetting>(`/system/ai-settings/${cap}`, data),
  reset: (cap: string) => del<AiSetting>(`/system/ai-settings/${cap}`),
  test: (cap: string, data: object) => post<AiTestResult>(`/system/ai-settings/${cap}/test`, data),
}

export const userCourseApi = {
  list: (params: object) => get<Page<UserCourseRow>>('/system/user-courses', params),
  detail: (id: number) => get<CourseDetail & { owner: UserCourseRow['owner'] }>(`/system/user-courses/${id}`),
  fileUrl: (id: number, itemId: number) => get<{ url: string }>(`/system/user-courses/${id}/items/${itemId}/file`),
  remove: (id: number) => del(`/system/user-courses/${id}`),
  copyToSystem: (id: number) => post<CourseRow>(`/system/user-courses/${id}/copy-to-system`),
}

export const recoApi = {
  dashboard: () => get<Dashboard>('/system/dashboard'),
  profile: (userId: number) => get<UserProfileData>(`/system/users/${userId}/profile`),
  config: () => get<{ config: RecoConfig; defaults: RecoConfig; tenant?: boolean }>('/system/reco/config'),
  saveConfig: (patch: object) => put<{ config: RecoConfig; defaults: RecoConfig }>('/system/reco/config', { patch }),
  pushes: (params: object) => get<Page<PushRow>>('/system/pushes', params),
  stats: (days = 30) => get<PushStats>('/system/pushes/stats', { days }),
  withdraw: (id: number) => post<PushRow>(`/system/pushes/${id}/withdraw`),
  approve: (id: number) => post<PushRow>(`/system/pushes/${id}/approve`),
  reject: (id: number) => post<PushRow>(`/system/pushes/${id}/reject`),
  runNow: () => post<Record<string, number>>('/system/pushes/run'),
  preview: (filters: object) => post<{ count: number; known_tags: string[] }>('/system/push-campaigns/preview', filters),
  createCampaign: (data: object) => post<{ id: number; target_count: number }>('/system/push-campaigns', data),
  campaigns: (params: object) => get<Page<CampaignRow>>('/system/push-campaigns', params),
}

export const aiTaskApi = {
  list: (params: object) => get<Page<AiTaskRow>>('/system/ai-tasks', params),
  summary: (days = 7) => get<AiTaskSummary>('/system/ai-tasks/summary', { days }),
  retry: (items: { kind: string; id: number }[]) =>
    post<{ retried: number; errors: { kind: string; id: number; message: string }[] }>('/system/ai-tasks/retry', { items }),
}

export const classApi = {
  list: (params: object) => get<Page<ClassRow>>('/system/classes', params),
  detail: (id: number) => get<ClassDetail>(`/system/classes/${id}`),
  report: (id: number) => get<ClassReport>(`/system/classes/${id}/report`),
  update: (id: number, data: { archived?: boolean; join_open?: boolean }) => patch(`/system/classes/${id}`, data),
  removeMember: (id: number, userId: number) => del(`/system/classes/${id}/members/${userId}`),
}

export const settingApi = {
  /** 学校里：删掉本校的这项设置，恢复成平台的 */
  reset: (key: string) => del(`/system/settings/${key}`),
  reminders: () =>
    get<{ value: ReminderTemplates; defaults: ReminderTemplates; placeholders: Record<string, string[]> }>('/system/settings/reminders'),
  saveReminders: (value: ReminderTemplates) =>
    put<{ value: ReminderTemplates; defaults: ReminderTemplates }>('/system/settings/reminders', { value }),
  calendar: () => get<{ value: { overrides: CalendarOverride[] } }>('/system/settings/calendar'),
  saveCalendar: (overrides: CalendarOverride[]) =>
    put<{ value: { overrides: CalendarOverride[] } }>('/system/settings/calendar', { value: { overrides } }),
  agreement: () => get<{ value: AgreementSetting; defaults: AgreementSetting }>('/system/settings/agreement'),
  saveAgreement: (value: AgreementSetting) => put<{ value: AgreementSetting }>('/system/settings/agreement', { value }),
  year: (year: number) => get<{ year: number; supported: boolean; days: CalendarDay[] }>('/system/settings/calendar/year', { year }),
}

export const tenantApi = {
  list: (params: object) => get<Page<TenantRow>>('/system/tenants', params),
  create: (data: object) => post<TenantRow>('/system/tenants', data),
  update: (id: number, data: object) => put<TenantRow>(`/system/tenants/${id}`, data),
  remove: (id: number) => del(`/system/tenants/${id}`),
  resetCode: (id: number) => post<{ join_code: string }>(`/system/tenants/${id}/join-code/reset`),
}
