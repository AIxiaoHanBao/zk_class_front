<script setup lang="ts">
import { ElMessage } from 'element-plus'
import { computed, onMounted, reactive, ref } from 'vue'
import { aiTaskApi } from '@/api'
import type { AiTaskRow, AiTaskSummary } from '@/api/types'
import { useUserStore } from '@/stores/user'

const store = useUserStore()
const rows = ref<AiTaskRow[]>([])
const total = ref(0)
const loading = ref(false)
const summary = ref<AiTaskSummary | null>(null)
const selected = ref<AiTaskRow[]>([])
const retrying = ref(false)
const query = reactive({ page: 1, size: 20, kind: '', status: '', keyword: '' })

const KINDS: [string, string][] = [
  ['video', '视频处理'],
  ['document', '文档处理'],
  ['subtitle', 'AI 字幕'],
  ['outline', 'AI 分章节'],
  ['kb', '知识库入库'],
  ['report', 'AI 笔记 / 总结 / 图谱'],
]
const STATUS: Record<string, [string, 'success' | 'danger' | 'warning' | 'info' | 'primary']> = {
  ready: ['完成', 'success'],
  failed: ['失败', 'danger'],
  processing: ['处理中', 'primary'],
  pending: ['排队中', 'info'],
}
const SUB: Record<string, string> = {
  lesson_note: 'AI 笔记',
  focus: '侧重点总结',
  graph: '知识图谱',
  note: '笔记',
  item: '课时',
  file: '文档',
  llm: '大模型',
  auto: '自动切分',
}
const fmt = (s: string) => new Date(s).toLocaleString('zh-CN', { hour12: false })
const pct = (v: number) => `${Math.round(v * 100)}%`
const canRetry = (r: AiTaskRow) => r.status === 'failed' || r.stuck
const sub = (r: AiTaskRow) => {
  if (r.kind === 'subtitle') {
    const [src, lang] = r.sub.split(':')
    return `${src === 'asr' ? '识别' : '翻译'} · ${lang}`
  }
  if (r.kind === 'video' || r.kind === 'document') return (r.title.split('.').pop() ?? '').toUpperCase()
  return SUB[r.sub] ?? r.sub
}
const cards = computed(() => (summary.value ? KINDS.map(([k]) => ({ k, ...summary.value!.by_kind[k] })) : []))

async function load() {
  loading.value = true
  try {
    const r = await aiTaskApi.list({
      page: query.page,
      size: query.size,
      kind: query.kind || undefined,
      status: query.status || undefined,
      keyword: query.keyword || undefined,
    })
    rows.value = r.items
    total.value = r.total
  } finally {
    loading.value = false
  }
}

async function loadSummary() {
  summary.value = await aiTaskApi.summary(7)
}

function filter(kind: string, status: string) {
  query.kind = kind
  query.status = status
  query.page = 1
  load()
}

async function retry(items: AiTaskRow[]) {
  retrying.value = true
  try {
    const r = await aiTaskApi.retry(items.map((x) => ({ kind: x.kind, id: x.id })))
    if (r.retried) ElMessage.success(`已重新排队 ${r.retried} 个任务`)
    if (r.errors.length) ElMessage.warning(r.errors.map((e) => e.message).join('；'))
    selected.value = []
    await Promise.all([load(), loadSummary()])
  } finally {
    retrying.value = false
  }
}

onMounted(() => {
  load()
  loadSummary()
})
</script>

<template>
  <div class="wrap">
    <div class="cards">
      <div
        v-for="c in cards"
        :key="c.k"
        class="kc-card stat"
        :class="{ on: query.kind === c.k }"
        @click="filter(c.k, '')"
      >
        <div class="name">{{ c.name }}</div>
        <div class="nums">
          <span>完成 <b>{{ c.ready }}</b></span>
          <span class="bad" @click.stop="filter(c.k, 'failed')">失败 <b>{{ c.failed }}</b></span>
          <span>进行中 <b>{{ c.active }}</b></span>
        </div>
        <div class="foot">
          失败率 {{ pct(c.fail_rate) }}
          <el-tag v-if="c.stuck" type="warning" size="small" round @click.stop="filter(c.k, 'stuck')">卡住 {{ c.stuck }}</el-tag>
        </div>
      </div>
    </div>

    <div class="kc-card">
      <div class="kc-toolbar">
        <el-select v-model="query.kind" placeholder="全部类型" clearable style="width: 180px" @change="filter(query.kind, query.status)">
          <el-option v-for="[k, n] in KINDS" :key="k" :label="n" :value="k" />
        </el-select>
        <el-select v-model="query.status" placeholder="全部状态" clearable style="width: 130px" @change="filter(query.kind, query.status)">
          <el-option label="失败" value="failed" />
          <el-option label="卡住" value="stuck" />
          <el-option label="处理中" value="processing" />
          <el-option label="排队中" value="pending" />
          <el-option label="完成" value="ready" />
        </el-select>
        <el-input v-model="query.keyword" placeholder="文件 / 课程 / 用户名 / 错误信息" clearable style="width: 260px" @change="filter(query.kind, query.status)" />
        <div class="spacer" />
        <span class="hint">近 7 天统计；管理员重试不向用户扣点</span>
        <el-button
          v-if="store.hasPerm('system:aitask:retry')"
          type="primary"
          :disabled="!selected.length"
          :loading="retrying"
          @click="retry(selected)"
        >
          重试选中（{{ selected.length }}）
        </el-button>
      </div>
      <el-table
        v-loading="loading"
        :data="rows"
        :row-key="(r: AiTaskRow) => `${r.kind}-${r.id}`"
        @selection-change="(v: AiTaskRow[]) => (selected = v)"
      >
        <el-table-column type="selection" width="44" :selectable="canRetry" />
        <el-table-column label="类型" min-width="130">
          <template #default="{ row }">
            <div>{{ row.kind_name }}</div>
            <div class="muted">{{ sub(row) }}</div>
          </template>
        </el-table-column>
        <el-table-column prop="title" label="对象" min-width="200" show-overflow-tooltip />
        <el-table-column prop="username" label="用户" min-width="110" />
        <el-table-column label="状态" width="110">
          <template #default="{ row }">
            <el-tag v-if="row.stuck" type="warning" size="small" round>卡住</el-tag>
            <el-tag v-else :type="STATUS[row.status]?.[1] ?? 'info'" size="small" round>{{ STATUS[row.status]?.[0] ?? row.status }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column label="失败原因" min-width="240" show-overflow-tooltip>
          <template #default="{ row }"><span class="err">{{ row.error }}</span></template>
        </el-table-column>
        <el-table-column label="更新时间" min-width="160">
          <template #default="{ row }">{{ fmt(row.updated_at) }}</template>
        </el-table-column>
        <el-table-column label="操作" width="80" fixed="right">
          <template #default="{ row }">
            <el-button v-if="canRetry(row)" v-perm="'system:aitask:retry'" link type="primary" @click="retry([row])">重试</el-button>
          </template>
        </el-table-column>
      </el-table>
      <div class="kc-pager">
        <el-pagination
          v-model:current-page="query.page"
          v-model:page-size="query.size"
          :total="total"
          layout="total, sizes, prev, pager, next"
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
  grid-template-columns: repeat(auto-fill, minmax(200px, 1fr));
  gap: 12px;
}
.stat {
  cursor: pointer;
  display: flex;
  flex-direction: column;
  gap: 6px;
  border: 1px solid transparent;
}
.stat.on {
  border-color: var(--kc-primary);
}
.name {
  font-weight: 600;
}
.nums {
  display: flex;
  gap: 10px;
  font-size: 13px;
  color: var(--kc-muted);
}
.nums b {
  color: var(--el-text-color-primary);
  font-size: 16px;
}
.nums .bad b {
  color: var(--el-color-danger);
}
.foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 12px;
  color: var(--kc-muted);
}
.hint,
.muted {
  color: var(--kc-muted);
  font-size: 12px;
}
.err {
  color: var(--el-color-danger);
  font-size: 13px;
}
</style>
