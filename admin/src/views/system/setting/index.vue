<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { computed, onMounted, reactive, ref } from 'vue'
import AppMarkdown from './AgreementPreview.vue'
import { settingApi } from '@/api'
import type { AgreementSetting, CalendarDay, CalendarOverride, ReminderTemplates } from '@/api/types'
import { useUserStore } from '@/stores/user'

const store = useUserStore()
// 学校里：这里改的是本校的设置，没改的项沿用平台
const school = computed(() => store.me?.tenant.current?.name ?? '')
async function resetToPlatform(key: string, label: string) {
  await ElMessageBox.confirm(`删掉${school.value}自己的「${label}」，恢复成跟平台一致？`, '恢复平台设置')
  await settingApi.reset(key)
  ElMessage.success('已恢复成平台设置')
  if (key === 'reminders') loadTpl()
  else if (key === 'agreement') loadAgreement()
  else loadCal()
}
const canEdit = computed(() => store.hasPerm('system:setting:update'))
const tab = ref('reminders')

// ---------- 提醒文案 ----------
const tpl = ref<ReminderTemplates | null>(null)
const defaults = ref<ReminderTemplates | null>(null)
const placeholders = ref<Record<string, string[]>>({})
const saving = ref(false)
const TEXTS: [keyof ReminderTemplates, string, string][] = [
  ['level1_title', '第 1 级提醒 · 标题', '计划开始后还没学'],
  ['level1_body', '第 1 级提醒 · 内容', ''],
  ['level2_title', '第 2 级提醒 · 标题', '再晚一些还没学，建议先学 10 分钟'],
  ['level2_body', '第 2 级提醒 · 内容', ''],
  ['encourage_title', '鼓励 · 标题', '连续拖延时每天最多一次'],
  ['encourage_idle', '鼓励 · 好几天没学', '用户允许 AI 分析时由 AI 改写，否则用这段'],
  ['encourage_missed', '鼓励 · 计划总没开始', ''],
]
const PH: Record<string, string> = { lesson: '课时名', course: '课程名', start: '计划开始时间', late: '已过分钟数', idle: '没学习的天数' }
const SAMPLE: Record<string, string | number> = { lesson: '第3讲 导数的应用', course: '高等数学（上）', start: '19:30', late: 12, idle: 3 }
const render = (s: string) => s.replace(/\{(\w+)\}/g, (m, k) => String(SAMPLE[k] ?? m))

async function loadTpl() {
  const r = await settingApi.reminders()
  tpl.value = JSON.parse(JSON.stringify(r.value))
  defaults.value = r.defaults
  placeholders.value = r.placeholders
}

async function saveTpl() {
  if (!tpl.value) return
  saving.value = true
  try {
    tpl.value = (await settingApi.saveReminders(tpl.value)).value
    ElMessage.success('已保存，下一次检查提醒（每 5 分钟）就用新文案')
  } finally {
    saving.value = false
  }
}

async function resetTpl() {
  await ElMessageBox.confirm('恢复默认文案和时间？保存后生效。', '恢复默认')
  tpl.value = JSON.parse(JSON.stringify(defaults.value))
}

// ---------- 用户协议 ----------
const agreement = ref<AgreementSetting | null>(null)
const publishedVersion = ref('')
const savingAg = ref(false)

async function loadAgreement() {
  const r = await settingApi.agreement()
  agreement.value = { ...r.value }
  publishedVersion.value = r.value.version
}

async function saveAgreement() {
  if (!agreement.value) return
  const bump = agreement.value.version !== publishedVersion.value
  await ElMessageBox.confirm(
    bump
      ? `发布新版本 ${agreement.value.version}：所有用户下次打开 App 时都要重新同意。确定发布？`
      : '版本号没变：只修改文字，已经同意过的用户不会被要求重新同意。确定保存？',
    '保存用户协议',
    { type: bump ? 'warning' : 'info' },
  )
  savingAg.value = true
  try {
    const r = await settingApi.saveAgreement(agreement.value)
    agreement.value = { ...r.value }
    publishedVersion.value = r.value.version
    ElMessage.success('已保存')
  } finally {
    savingAg.value = false
  }
}

// ---------- 节假日 ----------
const year = ref(new Date().getFullYear())
const days = ref<CalendarDay[]>([])
const supported = ref(true)
const overrides = ref<CalendarOverride[]>([])
const form = reactive<CalendarOverride>({ date: '', kind: 'holiday', name: '' })
const KIND: Record<string, [string, 'danger' | 'primary' | 'info']> = {
  holiday: ['放假', 'danger'],
  workday: ['上班 / 上课', 'primary'],
  weekend: ['按周末', 'info'],
}

async function loadCal() {
  const [c, y] = await Promise.all([settingApi.calendar(), settingApi.year(year.value)])
  overrides.value = c.value.overrides
  days.value = y.days
  supported.value = y.supported
}

async function saveCal(list: CalendarOverride[]) {
  overrides.value = (await settingApi.saveCalendar(list)).value.overrides
  const y = await settingApi.year(year.value)
  days.value = y.days
  ElMessage.success('已保存，用户下次重新排课时生效')
}

function addOverride() {
  if (!form.date) return ElMessage.warning('请选择日期')
  saveCal([...overrides.value.filter((o) => o.date !== form.date), { ...form }])
  form.date = ''
  form.name = ''
}

const grouped = computed(() => {
  const g: { name: string; kind: string; source: string; dates: string[] }[] = []
  for (const d of days.value) {
    const last = g[g.length - 1]
    const next = last && new Date(new Date(last.dates[last.dates.length - 1]).getTime() + 86400000).toISOString().slice(0, 10)
    if (last && next === d.date && last.name === d.name && last.kind === d.kind && last.source === d.source) last.dates.push(d.date)
    else g.push({ name: d.name, kind: d.kind, source: d.source, dates: [d.date] })
  }
  return g
})
const range = (ds: string[]) => (ds.length === 1 ? ds[0].slice(5) : `${ds[0].slice(5)} ~ ${ds[ds.length - 1].slice(5)}（${ds.length} 天）`)

onMounted(() => {
  loadTpl()
  loadCal()
  loadAgreement()
})
</script>

<template>
  <div class="kc-card">
    <el-alert
      v-if="school"
      type="info"
      :closable="false"
      show-icon
      :title="`正在编辑「${school}」的设置：本校没改的项沿用平台设置，只对本校成员生效`"
      class="banner"
    />
    <el-tabs v-model="tab">
      <el-tab-pane label="提醒文案" name="reminders">
        <el-form v-if="tpl" label-width="170px" style="max-width: 860px">
          <el-form-item label="提醒时间">
            计划开始后
            <el-input-number v-model="tpl.levels[0]" :min="1" :max="119" size="small" class="num" />
            分钟还没学发第 1 级，
            <el-input-number v-model="tpl.levels[1]" :min="2" :max="120" size="small" class="num" />
            分钟发第 2 级
          </el-form-item>
          <el-form-item label="鼓励发送时段">
            用户当地
            <el-input-number v-model="tpl.encourage_hours[0]" :min="0" :max="23" size="small" class="num" />
            点到
            <el-input-number v-model="tpl.encourage_hours[1]" :min="1" :max="24" size="small" class="num" />
            点
          </el-form-item>
          <el-form-item label="默认免打扰">
            <el-time-select v-model="tpl.default_quiet[0]" start="00:00" end="23:30" step="00:30" style="width: 110px" />
            <span class="unit">到</span>
            <el-time-select v-model="tpl.default_quiet[1]" start="00:00" end="23:30" step="00:30" style="width: 110px" />
            <span class="unit">用户没自己设置时使用</span>
          </el-form-item>
          <el-divider />
          <el-form-item v-for="[k, label, hint] in TEXTS" :key="k" :label="label">
            <div class="text">
              <el-input v-model="(tpl[k] as string)" :type="k.endsWith('title') ? 'text' : 'textarea'" :rows="2" maxlength="200" show-word-limit />
              <div class="ph">
                <span v-if="hint" class="unit">{{ hint }}</span>
                <span v-if="placeholders[k]?.length" class="unit">可用：</span>
                <el-tag v-for="p in placeholders[k] ?? []" :key="p" size="small" type="info" class="tag" @click="(tpl[k] as string) += `{${p}}`">
                  {{ '{' + p + '}' }} {{ PH[p] }}
                </el-tag>
              </div>
              <div class="preview">预览：{{ render(tpl[k] as string) }}</div>
            </div>
          </el-form-item>
          <el-form-item v-if="canEdit">
            <el-button v-if="school" @click="resetToPlatform('reminders', '提醒文案')">恢复成平台的</el-button>
            <el-button @click="resetTpl">恢复默认</el-button>
            <el-button type="primary" :loading="saving" @click="saveTpl">保存</el-button>
          </el-form-item>
        </el-form>
      </el-tab-pane>

      <el-tab-pane label="用户协议" name="agreement">
        <p class="hint">
          用户注册、登录时必须同意。同意时「允许 AI 分析我的笔记和标记」默认勾选（用户可以取消，之后也能在「我的」里关闭）。改了版本号再保存，所有用户下次打开 App 时会被要求重新同意。
        </p>
        <div v-if="agreement" class="ag">
          <el-form label-width="70px">
            <el-form-item label="版本号">
              <el-input v-model="agreement.version" maxlength="16" style="width: 160px" />
              <span class="unit">当前生效 {{ publishedVersion }}</span>
            </el-form-item>
            <el-form-item label="标题"><el-input v-model="agreement.title" maxlength="64" /></el-form-item>
            <el-form-item label="正文">
              <el-input v-model="agreement.content" type="textarea" :rows="22" placeholder="支持 Markdown" />
            </el-form-item>
            <el-form-item v-if="canEdit">
              <el-button v-if="school" @click="resetToPlatform('agreement', '用户协议')">用平台的协议</el-button>
              <el-button type="primary" :loading="savingAg" @click="saveAgreement">保存</el-button>
            </el-form-item>
          </el-form>
          <div class="ag-preview">
            <h3>{{ agreement.title }}</h3>
            <AppMarkdown :source="agreement.content" />
          </div>
        </div>
      </el-tab-pane>

      <el-tab-pane label="节假日" name="calendar">
        <p class="hint">
          排课默认识别国家法定节假日和调休（节假日按用户设置不学 / 按周末 / 自定义时长）。学校放假、补课，或者新一年的放假安排还没收录时，在这里按日期调整。
        </p>
        <div class="cal">
          <div>
            <h4>调整的日期</h4>
            <div v-if="canEdit" class="add">
              <el-date-picker v-model="form.date" type="date" value-format="YYYY-MM-DD" placeholder="日期" style="width: 150px" />
              <el-select v-model="form.kind" style="width: 130px">
                <el-option v-for="(v, k) in KIND" :key="k" :label="v[0]" :value="k" />
              </el-select>
              <el-input v-model="form.name" placeholder="名称，如：校运会" maxlength="32" style="width: 160px" />
              <el-button type="primary" @click="addOverride">添加</el-button>
            </div>
            <el-table :data="overrides" size="small" empty-text="没有调整，全部按法定安排">
              <el-table-column prop="date" label="日期" width="120" />
              <el-table-column label="当作" width="120">
                <template #default="{ row }"><el-tag :type="KIND[row.kind][1]" size="small">{{ KIND[row.kind][0] }}</el-tag></template>
              </el-table-column>
              <el-table-column prop="name" label="名称" min-width="120" />
              <el-table-column v-if="canEdit" width="70">
                <template #default="{ row }">
                  <el-button link type="danger" @click="saveCal(overrides.filter((o) => o.date !== row.date))">删除</el-button>
                </template>
              </el-table-column>
            </el-table>
          </div>
          <div>
            <h4>
              <el-input-number v-model="year" :min="2000" :max="2100" size="small" class="num" @change="loadCal" />
              年的放假与调休
            </h4>
            <el-alert v-if="!supported" type="warning" :closable="false" show-icon title="法定节假日数据还没收录这一年，排课按普通周末处理；可以在左边手动添加" />
            <el-timeline>
              <el-timeline-item v-for="g in grouped" :key="g.dates[0]" :type="KIND[g.kind][1]" :timestamp="range(g.dates)">
                {{ g.name }}
                <el-tag v-if="g.source === 'custom'" size="small" type="warning">平台调整</el-tag>
                <el-tag v-else-if="g.source === 'school'" size="small" type="success">本校调整</el-tag>
              </el-timeline-item>
            </el-timeline>
          </div>
        </div>
      </el-tab-pane>
    </el-tabs>
  </div>
</template>

<style scoped>
.num {
  width: 100px;
  margin: 0 6px;
}
.unit,
.hint {
  margin-left: 8px;
  color: var(--kc-muted);
  font-size: 12px;
}
.hint {
  margin: 0 0 12px;
  font-size: 13px;
}
.text {
  width: 100%;
}
.ph {
  display: flex;
  flex-wrap: wrap;
  gap: 4px;
  align-items: center;
  margin-top: 4px;
}
.ph .unit {
  margin-left: 0;
}
.tag {
  cursor: pointer;
}
.preview {
  color: var(--kc-muted);
  font-size: 12px;
  line-height: 1.6;
  margin-top: 2px;
}
.banner {
  margin-bottom: 8px;
}
.ag {
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
  gap: 24px;
}
.ag-preview {
  border: 1px solid var(--el-border-color-lighter);
  border-radius: 8px;
  padding: 4px 20px;
  max-height: 640px;
  overflow: auto;
}
.cal {
  display: grid;
  grid-template-columns: minmax(0, 3fr) minmax(0, 2fr);
  gap: 24px;
}
@media (max-width: 1000px) {
  .cal {
    grid-template-columns: 1fr;
  }
}
.add {
  display: flex;
  gap: 8px;
  margin-bottom: 10px;
  flex-wrap: wrap;
}
h4 {
  margin: 0 0 10px;
  display: flex;
  align-items: center;
}
h4 .num {
  margin-left: 0;
}
</style>
