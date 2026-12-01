export interface MenuNode {
  id: number
  parent_id: number
  name: string
  type: 'dir' | 'menu' | 'button'
  client: 'admin' | 'app'
  path: string
  component: string
  perms: string
  icon: string
  sort: number
  visible: boolean
  status: number
  children: MenuNode[]
}

export interface MeInfo {
  user: {
    id: number
    username: string
    nickname: string
    avatar: string | null
    region: string
  }
  roles: string[]
  posts: string[]
  perms: string[]
  data_scope: string
  menus: MenuNode[]
  membership: { plan: string; name: string; storage_quota_bytes: number; max_file_bytes: number }
  ai_quota: { period: string; granted: number; bonus: number; used: number; remaining: number }
}

export interface Brief {
  id: number
  code: string
  name: string
}

export interface UserRow {
  id: number
  username: string
  nickname: string
  email: string | null
  phone: string | null
  status: number
  region: string
  created_at: string
  last_login_at: string | null
  roles: Brief[]
  posts: Brief[]
}

export interface RoleRow {
  id: number
  code: string
  name: string
  data_scope: 'all' | 'class' | 'self'
  status: number
  built_in: boolean
  sort: number
  remark: string
  created_at: string
}

export interface PostRow {
  id: number
  code: string
  name: string
  sort: number
  status: number
  default_role_id: number | null
  remark: string
  created_at: string
}

export interface OperLogRow {
  id: number
  user_id: number | null
  username: string
  perms: string
  method: string
  path: string
  ip: string
  status_code: number
  cost_ms: number
  created_at: string
}

export interface PlanRow {
  id: number
  code: string
  name: string
  level: number
  storage_quota_bytes: number
  max_file_bytes: number
  monthly_ai_points: number
  max_video_minutes: number | null
  is_default: boolean
  status: number
}

export interface CostRow {
  id: number
  action: string
  name: string
  points: number
  unit: string
}

export interface BalanceRow {
  user_id: number
  username: string
  nickname: string
  period: string
  granted: number
  bonus: number
  used: number
  remaining: number
}

export type CourseStatus = 'draft' | 'published' | 'offline'
export type ItemKind = 'chapter' | 'video' | 'doc' | 'image' | 'link' | 'text'

export interface CourseRow {
  id: number
  title: string
  description: string
  tags: string[]
  category: string
  difficulty: number
  status: CourseStatus
  is_system: boolean
  cover_url: string | null
  cover_file_id: number | null
  lesson_count?: number
  learner_count?: number
  created_at: string
  updated_at: string
}

export interface CourseFile {
  id: number
  filename: string
  mime: string
  size: number
  status: string
}

export interface CourseItemNode {
  id: number
  parent_id: number | null
  kind: ItemKind
  title: string
  sort: number
  url: string
  content: string
  status: string
  file: CourseFile | null
  children?: CourseItemNode[]
}

export interface CourseDetail extends CourseRow {
  items: CourseItemNode[]
}

export interface UploadTicket {
  file_id: number
  upload_url: string
  method: 'PUT'
  headers: Record<string, string>
}

export type AiMode = 'none' | 'local' | 'remote' | 'api'

export interface AiSetting {
  capability: 'asr' | 'llm' | 'embedding'
  name: string
  modes: { value: AiMode; label: string }[]
  mode: AiMode | 'fake'
  base_url: string
  model: string
  api_key_masked: string
  has_api_key: boolean
  options: Record<string, string>
  source: 'db' | 'env'
  enabled: boolean
}

export interface AiTestResult {
  ok: boolean
  message: string
  latency_ms: number
}

export interface UserCourseRow extends CourseRow {
  owner: { id: number; username: string; nickname: string }
  storage_bytes: number
}

export interface RedeemBatch {
  batch_id: string
  plan: string
  duration_days: number
  note: string
  created_at: string
  expires_at: string | null
  total: number
  used: number
  void: number
}

export interface RedeemCodeRow {
  id: number
  tail: string
  plan: string
  duration_days: number
  batch_id: string
  status: 'unused' | 'used' | 'void'
  expires_at: string | null
  used_by: string | null
  used_at: string | null
}

export interface RedeemCreated {
  batch_id: string
  plan: string
  duration_days: number
  codes: string[]
}

export interface MemberDetail {
  username: string
  nickname: string
  plan: { name: string; level: number; storage_quota_bytes: number; monthly_ai_points: number }
  is_vip: boolean
  expires_at: string | null
  days_left: number | null
  storage: { used_bytes: number; quota_bytes: number; over_quota: boolean }
  grace: { over_quota_since: string; purge_at: string; days_left: number } | null
}
