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
