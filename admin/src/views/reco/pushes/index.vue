<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { recoApi } from '@/api'
import type { PushRow, PushStats } from '@/api/types'

const fmt = (s: string | null) => (s ? new Date(s).toLocaleString('zh-CN', { hour12: false }) : '—')
const pct = (v: number) => `${Math.round(v * 100)}%`
const STRATEGY: Record<string, string> = { course: '课程推荐', method: '学习方法', manual: '手动推送' }
const STATUS: Record<string, { label: string; type: 'success' | 'warning' | 'info' | 'danger' }> = {
  sent: { label: '已发送', type: 'success' },
  pending: { label: '待审核', type: 'warning' },
  withdrawn: { label: '已撤回', type: 'info' },
  rejected: { label: '已驳回', type: 'info' },
  blocked: { label: '内容拦截', type: 'danger' },
}

const rows = ref<PushRow[]>([])
const total = ref(0)
const loading = ref(false)
const query = reactive({ page: 1, size: 20, status: '', strategy: '', kind: '', username: '' })
const stats = ref<PushStats | null>(null)
const running = ref(false)

async function load() {
  loading.value = true
  try {
    const q = Object.fromEntries(Object.entries(query).filter(([, v]) => v !== ''))
    const r = await recoApi.pushes(q)
    rows.value = r.items
    total.value = r.total
    stats.value = await recoApi.stats(30)
  } finally {
    loading.value = false
  }
}

async function act(row: PushRow, kind: 'approve' | 'reject' | 'withdraw') {
  const label = { approve: '通过并发送', reject: '驳回', withdraw: '撤回' }[kind]
  await ElMessageBox.confirm(
    kind === 'withdraw' ? `撤回后用户的消息列表里就看不到这条了。确定撤回「${row.title}」？` : `${label}「${row.title}」？`,
    label,
    { type: kind === 'approve' ? 'info' : 'warning' },
  )
  await recoApi[kind](row.id)
  ElMessage.success(`已${label}`)
  load()
}

async function runNow() {
  running.value = true
  try {
    const r = await recoApi.runNow()
    ElMessage.success(`检查了 ${r.users} 个用户：发出 ${r.sent} 条，待审核 ${r.pending} 条，拦截 ${r.blocked} 条`)
    load()
  } finally {
    running.value = false
  }
}

function why(row: PushRow) {
  const d = row.detail as Record<string, unknown>
  if (row.strategy === 'course') {
    const tags = (d.matched_tags as string[]) ?? []
    const weak = (d.weak_tags as string[]) ?? []
    return `兴趣 ${d.interest} · 薄弱点 ${d.weak} · 热度 ${d.popularity}${tags.length ? `　兴趣标签：${tags.join('、')}` : ''}${weak.length ? `　疑问相关：${weak.join('、')}` : ''}`
  }
  if (row.strategy === 'method') return `拖延指数 ${d.procrastination ?? '—'}`
  return ''
}

onMounted(load)
</script>

<template>
  <div class="wrap">
    <div v-if="stats" class="cards">
      <div v-for="(s, k) in stats.by_strategy" :key="k" class="kc-card stat">
        <span class="label">{{ STRATEGY[k] ?? k }}（近 30 天）</span>
        <span class="value">{{ s.sent }} <small>条</small></span>
        <span class="sub">打开率 {{ pct(s.open_rate) }} · 转化率 {{ pct(s.convert_rate) }} · 不感兴趣 {{ s.dismissed }}</span>
      </div>
      <div class="kc-card stat">
        <span class="label">待审核</span>
        <span class="value" :class="{ warn: stats.pending }">{{ stats.pending }}</span>
        <span class="sub">策略设为人工审核时，推送先在这里等待</span>
      </div>
    </div>

    <div class="kc-card">
      <div class="toolbar">
        <el-select v-model="query.status" placeholder="状态" clearable style="width: 120px" @change="load">
          <el-option v-for="(v, k) in STATUS" :key="k" :label="v.label" :value="k" />
        </el-select>
        <el-select v-model="query.strategy" placeholder="类型" clearable style="width: 120px" @change="load">
          <el-option v-for="(v, k) in STRATEGY" :key="k" :label="v" :value="k" />
        </el-select>
        <el-input v-model="query.username" placeholder="用户名" clearable style="width: 160px" @keyup.enter="load" @clear="load" />
        <el-button @click="load">查询</el-button>
        <span class="spacer" />
        <el-button v-perm="'system:push:manage'" type="primary" :loading="running" @click="runNow">立即运行自动推荐</el-button>
      </div>
      <el-table v-loading="loading" :data="rows" row-key="id">
        <el-table-column prop="username" label="用户" min-width="110" />
        <el-table-column label="类型" width="100">
          <template #default="{ row }">{{ STRATEGY[row.strategy] ?? row.strategy }}</template>
        </el-table-column>
        <el-table-column label="内容" min-width="280">
          <template #default="{ row }">
            <div class="title">{{ row.title }}</div>
            <div class="body">{{ row.body }}</div>
            <div v-if="why(row)" class="why">得分 {{ row.score }}　{{ why(row) }}</div>
          </template>
        </el-table-column>
        <el-table-column label="状态" width="100">
          <template #default="{ row }">
            <el-tag :type="STATUS[row.status]?.type" size="small">{{ STATUS[row.status]?.label ?? row.status }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column label="效果" width="120">
          <template #default="{ row }">
            <span v-if="row.opened_at" class="ok">已打开</span>
            <span v-if="row.dismissed_at" class="bad">不感兴趣</span>
            <span v-if="!row.opened_at && !row.dismissed_at" class="muted">—</span>
          </template>
        </el-table-column>
        <el-table-column label="时间" min-width="150">
          <template #default="{ row }">{{ fmt(row.sent_at ?? row.created_at) }}</template>
        </el-table-column>
        <el-table-column label="操作" width="150" fixed="right">
          <template #default="{ row }">
            <template v-if="row.status === 'pending'">
              <el-button v-perm="'system:push:manage'" link type="primary" @click="act(row, 'approve')">通过</el-button>
              <el-button v-perm="'system:push:manage'" link type="danger" @click="act(row, 'reject')">驳回</el-button>
            </template>
            <el-button v-if="row.status === 'sent'" v-perm="'system:push:manage'" link type="danger" @click="act(row, 'withdraw')">
              撤回
            </el-button>
          </template>
        </el-table-column>
      </el-table>
      <div class="kc-pager">
        <el-pagination
          v-model:current-page="query.page"
          v-model:page-size="query.size"
          :total="total"
          layout="total, prev, pager, next"
          @change="load"
        />
      </div>
    </div>
  </div>
</template>

<style scoped>
.wrap {
  display: grid;
  gap: 16px;
}
.cards {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
  gap: 16px;
}
.stat {
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.label,
.sub,
.muted {
  color: var(--kc-muted);
  font-size: 13px;
}
.value {
  font-size: 26px;
  font-weight: 600;
  color: var(--kc-primary);
}
.value small {
  font-size: 13px;
  color: var(--kc-muted);
}
.value.warn {
  color: var(--el-color-warning);
}
.toolbar {
  display: flex;
  gap: 8px;
  align-items: center;
  margin-bottom: 12px;
  flex-wrap: wrap;
}
.spacer {
  flex: 1;
}
.title {
  font-weight: 600;
}
.body {
  color: var(--el-text-color-regular);
  font-size: 13px;
}
.why {
  color: var(--kc-muted);
  font-size: 12px;
  margin-top: 2px;
}
.ok {
  color: var(--el-color-success);
  margin-right: 6px;
}
.bad {
  color: var(--el-color-danger);
}
</style>
