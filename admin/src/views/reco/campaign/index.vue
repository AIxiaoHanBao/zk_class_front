<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { onMounted, reactive, ref, watch } from 'vue'
import { courseApi, recoApi } from '@/api'
import type { CampaignRow, CourseRow } from '@/api/types'

const fmt = (s: string) => new Date(s).toLocaleString('zh-CN', { hour12: false })
const pct = (v: number) => `${Math.round(v * 100)}%`

const form = reactive({ title: '', body: '', linkType: 'course' as 'course' | 'page' | 'none', courseId: undefined as number | undefined, page: '/plan' })
const filters = reactive({ tags: [] as string[], min_weight: 0.5, plan_level: 0, active_days: 0 })
const count = ref<number | null>(null)
const knownTags = ref<string[]>([])
const courses = ref<CourseRow[]>([])
const sending = ref(false)
const rows = ref<CampaignRow[]>([])
const total = ref(0)
const query = reactive({ page: 1, size: 20 })
const PAGES = [
  { label: '计划', value: '/plan' },
  { label: '课程广场', value: '/courses' },
  { label: '会员中心', value: '/me/member' },
  { label: 'AI 问答', value: '/kb' },
]

let timer: ReturnType<typeof setTimeout> | undefined
async function preview() {
  const r = await recoApi.preview(filters)
  count.value = r.count
  knownTags.value = r.known_tags
}
watch(filters, () => {
  clearTimeout(timer)
  timer = setTimeout(preview, 300)
})

async function load() {
  const r = await recoApi.campaigns(query)
  rows.value = r.items
  total.value = r.total
}

function link() {
  if (form.linkType === 'course') return form.courseId ? `/courses/${form.courseId}` : ''
  if (form.linkType === 'page') return form.page
  return ''
}

async function send() {
  if (!form.title.trim()) return ElMessage.warning('请填写标题')
  if (form.linkType === 'course' && !form.courseId) return ElMessage.warning('请选择要推荐的课程')
  await preview()
  if (!count.value) return ElMessage.warning('没有符合条件、且同意接收个性化推荐的用户')
  await ElMessageBox.confirm(`将发给 ${count.value} 个用户（站内消息），发出后可以在「推送记录」里撤回。确定发送？`, '发送推送', {
    type: 'warning',
  })
  sending.value = true
  try {
    const r = await recoApi.createCampaign({ title: form.title.trim(), body: form.body.trim(), link: link(), filters })
    ElMessage.success(`已发送给 ${r.target_count} 个用户`)
    form.title = ''
    form.body = ''
    load()
  } finally {
    sending.value = false
  }
}

function describe(f: CampaignRow['filters']) {
  const parts = []
  if (f.tags?.length) parts.push(`标签：${f.tags.join('、')}（权重≥${f.min_weight}）`)
  if (f.plan_level) parts.push(`VIP${f.plan_level} 及以上`)
  if (f.active_days) parts.push(`${f.active_days} 天内活跃`)
  return parts.join('；') || '全部同意推荐的用户'
}

onMounted(async () => {
  courses.value = (await courseApi.list({ status: 'published', page: 1, size: 100 })).items
  preview()
  load()
})
</script>

<template>
  <div class="wrap">
    <div class="kc-card">
      <h3>新建推送</h3>
      <el-form label-width="90px" style="max-width: 720px">
        <el-form-item label="标题"><el-input v-model="form.title" maxlength="64" show-word-limit placeholder="如：《线性代数》新增了习题课" /></el-form-item>
        <el-form-item label="内容"><el-input v-model="form.body" type="textarea" :rows="3" maxlength="500" show-word-limit /></el-form-item>
        <el-form-item label="点开去哪">
          <el-radio-group v-model="form.linkType">
            <el-radio-button value="course">某门课程</el-radio-button>
            <el-radio-button value="page">App 页面</el-radio-button>
            <el-radio-button value="none">不跳转</el-radio-button>
          </el-radio-group>
        </el-form-item>
        <el-form-item v-if="form.linkType === 'course'" label="课程">
          <el-select v-model="form.courseId" filterable placeholder="选择课程广场里的课程" style="width: 320px">
            <el-option v-for="c in courses" :key="c.id" :label="c.title" :value="c.id" />
          </el-select>
        </el-form-item>
        <el-form-item v-if="form.linkType === 'page'" label="页面">
          <el-select v-model="form.page" style="width: 200px">
            <el-option v-for="p in PAGES" :key="p.value" :label="p.label" :value="p.value" />
          </el-select>
        </el-form-item>

        <el-divider content-position="left">发给谁</el-divider>
        <el-form-item label="兴趣标签">
          <el-select v-model="filters.tags" multiple filterable allow-create default-first-option placeholder="不选 = 不限" style="width: 420px">
            <el-option v-for="t in knownTags" :key="t" :label="t" :value="t" />
          </el-select>
          <span class="unit">权重 ≥</span>
          <el-input-number v-model="filters.min_weight" :min="0" :step="0.5" :precision="1" size="small" style="width: 110px" />
        </el-form-item>
        <el-form-item label="会员">
          <el-select v-model="filters.plan_level" style="width: 160px">
            <el-option label="不限" :value="0" />
            <el-option label="VIP1 及以上" :value="1" />
            <el-option label="VIP2 及以上" :value="2" />
            <el-option label="VIP3" :value="3" />
          </el-select>
        </el-form-item>
        <el-form-item label="活跃">
          <el-select v-model="filters.active_days" style="width: 160px">
            <el-option label="不限" :value="0" />
            <el-option label="7 天内学过" :value="7" />
            <el-option label="30 天内学过" :value="30" />
          </el-select>
        </el-form-item>
        <el-form-item>
          <span class="count">预计发给 <b>{{ count ?? '…' }}</b> 人</span>
          <span class="unit">只发给同意了「接收个性化推荐」的用户</span>
        </el-form-item>
        <el-form-item>
          <el-button type="primary" :loading="sending" @click="send">发送</el-button>
        </el-form-item>
      </el-form>
    </div>

    <div class="kc-card">
      <h3>发送记录</h3>
      <el-table :data="rows" row-key="id" empty-text="还没有手动推送">
        <el-table-column label="推送" min-width="240">
          <template #default="{ row }">
            <div class="title">{{ row.title }}</div>
            <div class="body">{{ row.body }}</div>
          </template>
        </el-table-column>
        <el-table-column label="人群" min-width="200">
          <template #default="{ row }">{{ describe(row.filters) }}</template>
        </el-table-column>
        <el-table-column label="效果" min-width="200">
          <template #default="{ row }">
            发 {{ row.sent }} · 打开 {{ row.opened }}（{{ pct(row.open_rate) }}）· 转化 {{ row.converted }}（{{ pct(row.convert_rate) }}）
          </template>
        </el-table-column>
        <el-table-column label="时间" min-width="150">
          <template #default="{ row }">{{ fmt(row.created_at) }}</template>
        </el-table-column>
      </el-table>
      <div class="kc-pager">
        <el-pagination v-model:current-page="query.page" v-model:page-size="query.size" :total="total" layout="total, prev, pager, next" @change="load" />
      </div>
    </div>
  </div>
</template>

<style scoped>
.wrap {
  display: grid;
  gap: 16px;
}
h3 {
  margin: 0 0 12px;
}
.unit {
  margin-left: 8px;
  color: var(--kc-muted);
  font-size: 13px;
}
.count b {
  font-size: 20px;
  color: var(--kc-primary);
}
.title {
  font-weight: 600;
}
.body {
  color: var(--kc-muted);
  font-size: 13px;
}
</style>
