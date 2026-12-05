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
    must_change_password?: boolean // 初始密码：登录后先改密码
  }
  roles: string[]
  posts: string[]
  perms: string[]
  data_scope: string
  menus: MenuNode[]
  membership: { plan: string; name: string; storage_quota_bytes: number; max_file_bytes: number }
  ai_quota: { period: string; granted: number; bonus: number; used: number; remaining: number; source?: string }
  tenant: { current: TenantBrief | null; mine: TenantBrief[] }
}

export interface TenantBrief {
  id: number
  code: string
  name: string
}

export interface TenantRow extends TenantBrief {
  status: number
  contact: string
  phone: string
  remark: string
  expires_at: string | null
  max_members: number | null
  join_code: string
  join_open: boolean
  ai_pool_enabled: boolean
  ai_pool_total: number
  ai_pool_used: number
  members: number
  classes?: number
  courses?: number
  usable: boolean
  created_at: string
}

export interface SchoolPool {
  school: string
  enabled: boolean
  total: number
  used: number
  remaining: number
  by_user: { username: string; nickname: string; points: number; calls: number }[]
  by_action: { action: string; points: number; calls: number }[]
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
  // 在学校里：本校身份
  member_status?: string
  remark?: string
  joined_at?: string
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

export interface StrategyStats {
  sent: number
  opened: number
  dismissed: number
  converted: number
  open_rate: number
  convert_rate: number
}

export interface PushStats {
  days: number
  by_strategy: Record<string, StrategyStats>
  pending: number
}

export interface Dashboard {
  scope: string
  users: number
  dau: number
  wau: number
  trend: { date: string; minutes: number; active: number }[]
  courses_joined: number
  courses_finished: number
  completion_rate: number
  items_done: number
  procrastination: Record<string, number>
  popular: { course_id: number; title: string; joins: number; minutes: number }[]
  weak: { item_id: number; item: string; course: string; users: number; questions: number }[]
  push: PushStats | null
}

export interface PushRow {
  id: number
  user_id: number
  username: string | null
  kind: 'auto' | 'manual'
  strategy: string
  course_id: number | null
  course: string | null
  title: string
  body: string
  link: string
  score: number
  detail: Record<string, unknown>
  status: 'pending' | 'sent' | 'withdrawn' | 'rejected' | 'blocked'
  created_at: string
  sent_at: string | null
  opened_at: string | null
  dismissed_at: string | null
}

export interface CampaignRow extends StrategyStats {
  id: number
  title: string
  body: string
  link: string
  filters: { tags: string[]; min_weight: number; plan_level: number; active_days: number }
  target_count: number
  created_at: string
}

export interface RecoConfig {
  weights: Record<string, number>
  half_life_days: number
  window_days: number
  rank: { alpha: number; beta: number; gamma: number; min_score: number }
  push: { daily_limit: number; weekly_limit: number; dedup_days: number; hours: [number, number] }
  strategies: Record<string, { name: string; enabled: boolean; review: boolean }>
}

export interface UserProfileData {
  user_id: number
  allow_personalized_push: boolean
  allow_ai_analysis: boolean
  tags: Record<string, number>
  weak: { course: string; item: string; questions: number; rewatch?: number; notes: string[] }[]
  stats: {
    minutes_7d: number
    minutes_30d: number
    active_days_30: number
    procrastination: number | null
    last_active: string | null
    courses: number
  }
  computed_at: string
  pushes: PushRow[]
}

export interface AiTaskRow {
  kind: string
  kind_name: string
  id: number
  sub: string
  status: string
  stuck: boolean
  error: string
  title: string
  user_id: number | null
  username: string
  created_at: string
  updated_at: string
}

export interface AiTaskKindStat {
  name: string
  ready: number
  failed: number
  active: number
  stuck: number
  fail_rate: number
}

export interface AiTaskSummary {
  days: number
  by_kind: Record<string, AiTaskKindStat>
}

export interface ClassRow {
  id: number
  name: string
  description: string
  owner_id: number
  owner: string
  invite_code: string
  join_open: boolean
  need_approval: boolean
  archived: boolean
  students: number
  pending: number
  courses: number
  assignments: number
  created_at: string
}

export interface ClassMemberStat {
  user_id: number
  name: string
  username: string
  role: string
  status: string
  muted: boolean
  joined_at: string
  minutes_7d: number
  last_active: string | null
  items_done: number
  submitted: number
  procrastination: number | null
}

export interface ClassDetail {
  id: number
  name: string
  description: string
  owner: string
  invite_code: string
  join_open: boolean
  need_approval: boolean
  archived: boolean
  courses: { id: number; title: string }[]
  total_items: number
  assignments: number
  members: ClassMemberStat[]
}

export interface ReminderTemplates {
  levels: [number, number]
  level1_title: string
  level1_body: string
  level2_title: string
  level2_body: string
  encourage_title: string
  encourage_idle: string
  encourage_missed: string
  encourage_hours: [number, number]
  default_quiet: [string, string]
}

export interface CalendarOverride {
  date: string
  kind: 'holiday' | 'workday' | 'weekend'
  name: string
}

export interface CalendarDay extends CalendarOverride {
  source: 'law' | 'custom' | 'school'
}

export interface ClassReport {
  overview: {
    students: number
    pending: number
    active_7d: number
    minutes_7d: number
    lessons: number
    avg_completion: number
    finished_all: number
    assignments: number
    submit_rate: number | null
    avg_score: number | null
    at_risk: number
  }
  trend: { date: string; minutes: number; active: number }[]
  courses: {
    id: number
    title: string
    lessons: number
    avg_completion: number
    finished: number
    not_started: number
    items: {
      id: number
      title: string
      kind: string
      done: number
      questions: number
      rewatch: number
      rewatch_users: number
      skip: number
      hotspot: { start_ms: number; end_ms: number; count: number; users: number } | null
    }[]
  }[]
  assignments: { id: number; title: string; due_at: string | null; max_score: number; submitted: number; late: number; graded: number; avg_score: number | null }[]
  students: { user_id: number; name: string; completion: number; missing: number; avg_score: number | null; risk: string[] }[]
}

export interface AgreementSetting {
  version: string
  title: string
  content: string
}

/** Excel 导入：每行怎么处理 */
export interface ImportRow {
  row: number
  username: string
  nickname: string
  phone: string
  email: string
  role: string
  remark: string
  action: 'create' | 'join' | 'skip' | 'error'
  message: string
}

export interface ImportResult {
  rows: ImportRow[]
  summary: { create: number; join: number; skip: number; error: number }
  done: boolean
}
