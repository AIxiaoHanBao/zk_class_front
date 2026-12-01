<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { computed, onMounted, reactive, ref } from 'vue'
import { classApi } from '@/api'
import type { ClassDetail, ClassReport, ClassRow } from '@/api/types'

const rows = ref<ClassRow[]>([])
const total = ref(0)
const loading = ref(false)
const query = reactive({ page: 1, size: 20, keyword: '', archived: false as boolean | '' })
const detail = ref<ClassDetail | null>(null)
const report = ref<ClassReport | null>(null)
const mmss = (ms: number) => {
  const s = Math.floor(ms / 1000)
  return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`
}
const pctOf = (v: number) => `${Math.round(v * 100)}%`
const riskOf = (uid: number) => report.value?.students.find((s) => s.user_id === uid)?.risk ?? []
const drawer = ref(false)

const fmt = (s: string) => new Date(s).toLocaleDateString('zh-CN')
const ago = (s: string | null) => {
  if (!s) return '从未'
  const d = (Date.now() - new Date(s).getTime()) / 86400000
  return d < 1 ? '今天' : d < 2 ? '昨天' : `${Math.floor(d)} 天前`
}
const students = computed(() => detail.value?.members.filter((m) => m.role === 'student') ?? [])
const progress = (done: number) => {
  const total = detail.value?.total_items ?? 0
  return total ? Math.round((done / total) * 100) : 0
}
const procrastType = (v: number | null) => (v == null ? 'info' : v >= 60 ? 'danger' : v >= 30 ? 'warning' : 'success')

async function load() {
  loading.value = true
  try {
    const r = await classApi.list({
      page: query.page,
      size: query.size,
      keyword: query.keyword || undefined,
      archived: query.archived === '' ? undefined : query.archived,
    })
    rows.value = r.items
    total.value = r.total
  } finally {
    loading.value = false
  }
}

async function open(row: ClassRow) {
  ;[detail.value, report.value] = await Promise.all([classApi.detail(row.id), classApi.report(row.id)])
  drawer.value = true
}

async function toggle(row: ClassRow, data: { archived?: boolean; join_open?: boolean }) {
  if (data.archived) {
    await ElMessageBox.confirm(`归档「${row.name}」？归档后不能再用邀请码加入，成员仍能查看历史内容。`, '归档班级')
  }
  await classApi.update(row.id, data)
  ElMessage.success('已更新')
  load()
}

async function remove(uid: number, name: string) {
  if (!detail.value) return
  await ElMessageBox.confirm(`把 ${name} 移出「${detail.value.name}」？`, '移除成员', { type: 'warning' })
  await classApi.removeMember(detail.value.id, uid)
  ;[detail.value, report.value] = await Promise.all([classApi.detail(detail.value.id), classApi.report(detail.value.id)])
  load()
}

onMounted(load)
</script>

<template>
  <div class="kc-card">
    <div class="kc-toolbar">
      <el-input v-model="query.keyword" placeholder="班级名 / 邀请码 / 创建者" clearable style="width: 240px" @change="load" />
      <el-select v-model="query.archived" style="width: 130px" @change="load">
        <el-option label="进行中" :value="false" />
        <el-option label="已归档" :value="true" />
        <el-option label="全部" value="" />
      </el-select>
      <div class="spacer" />
      <span class="hint">教师只能看到自己创建的班级</span>
    </div>
    <el-table v-loading="loading" :data="rows" row-key="id" @row-click="open">
      <el-table-column label="班级" min-width="200">
        <template #default="{ row }">
          <div class="name">{{ row.name }}</div>
          <div class="muted">{{ row.description }}</div>
        </template>
      </el-table-column>
      <el-table-column prop="owner" label="创建者" min-width="110" />
      <el-table-column label="邀请码" width="100"><template #default="{ row }"><code>{{ row.invite_code }}</code></template></el-table-column>
      <el-table-column label="学生" width="90">
        <template #default="{ row }">
          {{ row.students }}
          <el-tag v-if="row.pending" type="warning" size="small" round>+{{ row.pending }}</el-tag>
        </template>
      </el-table-column>
      <el-table-column prop="courses" label="课程" width="70" />
      <el-table-column prop="assignments" label="作业" width="70" />
      <el-table-column label="加入" width="90">
        <template #default="{ row }">
          <el-switch
            v-perm="'system:class:update'"
            :model-value="row.join_open"
            :disabled="row.archived"
            @click.stop
            @change="(v: boolean) => toggle(row, { join_open: v })"
          />
        </template>
      </el-table-column>
      <el-table-column label="创建时间" width="110"><template #default="{ row }">{{ fmt(row.created_at) }}</template></el-table-column>
      <el-table-column label="操作" width="120" fixed="right">
        <template #default="{ row }">
          <el-button link type="primary" @click.stop="open(row)">学情</el-button>
          <el-button v-perm="'system:class:update'" link :type="row.archived ? 'primary' : 'danger'" @click.stop="toggle(row, { archived: !row.archived })">
            {{ row.archived ? '恢复' : '归档' }}
          </el-button>
        </template>
      </el-table-column>
    </el-table>
    <div class="kc-pager">
      <el-pagination v-model:current-page="query.page" v-model:page-size="query.size" :total="total" layout="total, sizes, prev, pager, next" @change="load" />
    </div>
  </div>

  <el-drawer v-model="drawer" :title="detail?.name" size="860px">
    <template v-if="detail">
      <p class="muted">
        创建者 {{ detail.owner }} · 邀请码 <code>{{ detail.invite_code }}</code> · {{ students.length }} 名学生 · 作业 {{ detail.assignments }} 份
      </p>
      <div class="courses">
        <span class="muted">班级课程（共 {{ detail.total_items }} 个课时）：</span>
        <el-tag v-for="c in detail.courses" :key="c.id" size="small">{{ c.title }}</el-tag>
        <span v-if="!detail.courses.length" class="muted">还没有布置课程</span>
      </div>
      <div v-if="report" class="overview">
        <div><b>{{ pctOf(report.overview.avg_completion) }}</b><span>平均完成度</span></div>
        <div><b>{{ report.overview.active_7d }}/{{ report.overview.students }}</b><span>近 7 天学习</span></div>
        <div><b>{{ report.overview.minutes_7d }}</b><span>近 7 天分钟</span></div>
        <div><b>{{ report.overview.submit_rate == null ? '—' : pctOf(report.overview.submit_rate) }}</b><span>作业提交率</span></div>
        <div :class="{ warn: report.overview.at_risk }"><b>{{ report.overview.at_risk }}</b><span>需要关注</span></div>
      </div>
      <h4>课程完成情况</h4>
      <el-collapse v-if="report?.courses.length">
        <el-collapse-item v-for="c in report.courses" :key="c.id" :name="c.id">
          <template #title>
            <div class="ctitle">
              <span>{{ c.title }}</span>
              <el-progress :percentage="Math.round(c.avg_completion * 100)" :stroke-width="8" style="width: 160px" />
              <span class="muted">学完 {{ c.finished }} 人 · 未开始 {{ c.not_started }} 人</span>
            </div>
          </template>
          <el-table :data="c.items" size="small">
            <el-table-column prop="title" label="课时" min-width="200" show-overflow-tooltip />
            <el-table-column label="完成" width="200">
              <template #default="{ row }">
                <el-progress :percentage="report.overview.students ? Math.round((row.done / report.overview.students) * 100) : 0" :stroke-width="6">
                  {{ row.done }}/{{ report.overview.students }}
                </el-progress>
              </template>
            </el-table-column>
            <el-table-column label="回看" min-width="150">
              <template #default="{ row }">
                <span>{{ row.rewatch }} 次</span>
                <div v-if="row.hotspot" class="err small">{{ mmss(row.hotspot.start_ms) }}–{{ mmss(row.hotspot.end_ms) }} 被 {{ row.hotspot.users }} 人回看</div>
              </template>
            </el-table-column>
            <el-table-column label="疑问标记" width="90">
              <template #default="{ row }"><span :class="{ err: row.questions }">{{ row.questions }}</span></template>
            </el-table-column>
          </el-table>
        </el-collapse-item>
      </el-collapse>
      <h4>学生</h4>
      <el-table :data="students" size="small" empty-text="还没有学生">
        <el-table-column label="学生" min-width="120">
          <template #default="{ row }">
            {{ row.name }}
            <el-tag v-if="row.status === 'pending'" type="warning" size="small">待审核</el-tag>
            <div class="muted">{{ row.username }}</div>
          </template>
        </el-table-column>
        <el-table-column label="课程完成" min-width="120">
          <template #default="{ row }">
            <el-progress :percentage="progress(row.items_done)" :stroke-width="8" />
          </template>
        </el-table-column>
        <el-table-column label="近 7 天" width="80"><template #default="{ row }">{{ row.minutes_7d }} 分钟</template></el-table-column>
        <el-table-column label="最近学习" width="80"><template #default="{ row }">{{ ago(row.last_active) }}</template></el-table-column>
        <el-table-column label="作业" width="70"><template #default="{ row }">{{ row.submitted }}/{{ detail.assignments }}</template></el-table-column>
        <el-table-column label="需要关注" min-width="140">
          <template #default="{ row }">
            <el-tag v-for="r in riskOf(row.user_id)" :key="r" type="danger" size="small" class="risk">{{ r }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column label="拖延" width="70">
          <template #default="{ row }">
            <el-tag :type="procrastType(row.procrastination)" size="small" round>{{ row.procrastination ?? '—' }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column label="" width="60">
          <template #default="{ row }">
            <el-button v-perm="'system:class:member'" link type="danger" @click="remove(row.user_id, row.name)">移除</el-button>
          </template>
        </el-table-column>
      </el-table>
      <p class="muted tip">拖延指数 0–100，越高越容易拖延（每天凌晨更新）；完成度按班级课程的课时计算。</p>
    </template>
  </el-drawer>
</template>

<style scoped>
.hint,
.muted {
  color: var(--kc-muted);
  font-size: 12px;
}
.name {
  font-weight: 600;
}
.courses {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  align-items: center;
  margin-top: 8px;
}
.tip {
  margin-top: 10px;
}
.overview {
  display: grid;
  grid-template-columns: repeat(5, 1fr);
  gap: 8px;
  margin: 14px 0;
}
.overview > div {
  background: var(--el-fill-color-light);
  border-radius: 8px;
  padding: 10px;
  display: flex;
  flex-direction: column;
}
.overview b {
  font-size: 18px;
  color: var(--kc-primary);
}
.overview span {
  font-size: 12px;
  color: var(--kc-muted);
}
.overview .warn b {
  color: var(--el-color-danger);
}
h4 {
  margin: 16px 0 6px;
}
.ctitle {
  display: flex;
  align-items: center;
  gap: 12px;
  width: 100%;
}
.ctitle > span:first-child {
  font-weight: 600;
  min-width: 120px;
}
.err {
  color: var(--el-color-danger);
}
.small {
  font-size: 12px;
}
.risk {
  margin: 0 4px 2px 0;
}
:deep(.el-table__row) {
  cursor: pointer;
}
</style>
