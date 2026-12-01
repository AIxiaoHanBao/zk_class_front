<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { computed, onMounted, reactive, ref } from 'vue'
import { billingApi, redeemApi } from '@/api'
import type { MemberDetail, PlanRow, RedeemBatch, RedeemCodeRow, RedeemCreated } from '@/api/types'

const fmt = (s: string | null) => (s ? new Date(s).toLocaleString('zh-CN', { hour12: false }) : '—')
const gb = (b: number) => `${(b / 1024 ** 3).toFixed(b >= 10 * 1024 ** 3 ? 0 : 1)} GB`
const STATUS: Record<string, { label: string; type: 'success' | 'info' | 'danger' }> = {
  unused: { label: '未使用', type: 'success' },
  used: { label: '已使用', type: 'info' },
  void: { label: '已作废', type: 'danger' },
}

const plans = ref<PlanRow[]>([])
const vipPlans = computed(() => plans.value.filter((p) => p.level > 0 && p.status === 1))

// ---------------- 批次列表 ----------------
const batches = ref<RedeemBatch[]>([])
const total = ref(0)
const query = reactive({ page: 1, size: 20 })
async function loadBatches() {
  const r = await redeemApi.batches(query)
  batches.value = r.items
  total.value = r.total
}

// ---------------- 生成 ----------------
const showCreate = ref(false)
const form = reactive({ plan_id: undefined as number | undefined, duration_days: 30, count: 10, expires_at: null as Date | null, note: '' })
const creating = ref(false)
const created = ref<RedeemCreated | null>(null)

async function create() {
  if (!form.plan_id) return ElMessage.warning('请选择档位')
  creating.value = true
  try {
    created.value = await redeemApi.create({
      plan_id: form.plan_id,
      duration_days: form.duration_days,
      count: form.count,
      expires_at: form.expires_at ? new Date(form.expires_at.getTime() + 86400000 - 1000).toISOString() : null,
      note: form.note,
    })
    showCreate.value = false
    loadBatches()
  } finally {
    creating.value = false
  }
}

function downloadCsv(c: RedeemCreated) {
  const lines = ['兑换码,档位,天数,批次', ...c.codes.map((code) => `${code},${c.plan},${c.duration_days},${c.batch_id}`)]
  const blob = new Blob(['﻿' + lines.join('\n')], { type: 'text/csv;charset=utf-8' }) // 带 BOM，Excel 打开不乱码
  const a = document.createElement('a')
  a.href = URL.createObjectURL(blob)
  a.download = `兑换码-${c.plan}-${c.duration_days}天-${c.batch_id}.csv`
  a.click()
  URL.revokeObjectURL(a.href)
}

async function copyAll(c: RedeemCreated) {
  await navigator.clipboard.writeText(c.codes.join('\n'))
  ElMessage.success(`已复制 ${c.codes.length} 个兑换码`)
}

async function closeCreated() {
  await ElMessageBox.confirm('关闭后无法再查看这些兑换码的明文（数据库只存哈希）。确认已经导出保存了吗？', '提示', {
    confirmButtonText: '已保存，关闭',
    cancelButtonText: '再看看',
  })
  created.value = null
}

// ---------------- 批次详情 ----------------
const detail = ref<RedeemBatch | null>(null)
const codes = ref<RedeemCodeRow[]>([])
const codeTotal = ref(0)
const codeQuery = reactive({ page: 1, size: 50, status: '' })
async function openBatch(b: RedeemBatch) {
  detail.value = b
  codeQuery.page = 1
  codeQuery.status = ''
  await loadCodes()
}
async function loadCodes() {
  if (!detail.value) return
  const r = await redeemApi.codes({ batch_id: detail.value.batch_id, ...codeQuery, status: codeQuery.status || undefined })
  codes.value = r.items
  codeTotal.value = r.total
}

async function voidBatch(b: RedeemBatch) {
  const left = b.total - b.used - b.void
  await ElMessageBox.confirm(`作废这一批还没用过的 ${left} 个兑换码？已经兑换的不受影响。`, '作废', { type: 'warning' })
  const r = await redeemApi.voidBatch(b.batch_id)
  ElMessage.success(`已作废 ${r.voided} 个`)
  loadBatches()
  if (detail.value?.batch_id === b.batch_id) loadCodes()
}
async function voidOne(c: RedeemCodeRow) {
  await ElMessageBox.confirm(`作废尾号 ${c.tail} 的兑换码？`, '作废', { type: 'warning' })
  await redeemApi.voidCodes([c.id])
  ElMessage.success('已作废')
  loadCodes()
  loadBatches()
}

// ---------------- 会员查询 / 手动开通 ----------------
const lookupName = ref('')
const member = ref<MemberDetail | null>(null)
async function lookup() {
  if (!lookupName.value.trim()) return
  member.value = await redeemApi.member(lookupName.value.trim())
}

const showGrant = ref(false)
const grantForm = reactive({ username: '', plan_id: undefined as number | undefined, days: 30 })
async function grant() {
  if (!grantForm.username.trim() || !grantForm.plan_id) return ElMessage.warning('请填写用户名并选择档位')
  const r = await redeemApi.grant({ username: grantForm.username.trim(), plan_id: grantForm.plan_id, days: grantForm.days })
  ElMessage.success(`已为 ${r.username} 开通 ${r.plan}，到期 ${fmt(r.expires_at)}`)
  showGrant.value = false
  if (member.value?.username === r.username) lookup()
}
function openGrant(username = '') {
  grantForm.username = username
  grantForm.plan_id = vipPlans.value[0]?.id
  grantForm.days = 30
  showGrant.value = true
}

async function extendGrace() {
  if (!member.value) return
  const { value } = await ElMessageBox.prompt(`把「${member.value.username}」的超额宽限期延长多少天？`, '延长宽限期', {
    inputValue: '30',
    inputPattern: /^\d{1,3}$/,
    inputErrorMessage: '请输入 1~365 的天数',
  })
  const r = await redeemApi.extendGrace(member.value.username, Number(value))
  ElMessage.success(`清除时间延后到 ${fmt(r.purge_at)}`)
  lookup()
}

onMounted(async () => {
  plans.value = await billingApi.plans()
  form.plan_id = vipPlans.value[0]?.id
  loadBatches()
})
</script>

<template>
  <div class="wrap">
    <div class="kc-card">
      <div class="head">
        <h3>兑换码批次</h3>
        <div>
          <el-button v-perm="'system:member:grant'" @click="openGrant()">手动开通会员</el-button>
          <el-button v-perm="'system:redeem:create'" type="primary" @click="showCreate = true">生成兑换码</el-button>
        </div>
      </div>
      <el-table :data="batches" row-key="batch_id">
        <el-table-column prop="batch_id" label="批次" min-width="170" />
        <el-table-column label="档位 / 时长" min-width="120">
          <template #default="{ row }">{{ row.plan }} · {{ row.duration_days }} 天</template>
        </el-table-column>
        <el-table-column prop="note" label="备注" min-width="120" show-overflow-tooltip />
        <el-table-column label="使用情况" min-width="160">
          <template #default="{ row }">
            共 {{ row.total }}，已用 {{ row.used }}<span v-if="row.void">，作废 {{ row.void }}</span>
          </template>
        </el-table-column>
        <el-table-column label="兑换截止" min-width="160">
          <template #default="{ row }">{{ row.expires_at ? fmt(row.expires_at) : '不限' }}</template>
        </el-table-column>
        <el-table-column label="生成时间" min-width="160">
          <template #default="{ row }">{{ fmt(row.created_at) }}</template>
        </el-table-column>
        <el-table-column label="操作" width="150" fixed="right">
          <template #default="{ row }">
            <el-button link type="primary" @click="openBatch(row)">明细</el-button>
            <el-button
              v-if="row.total - row.used - row.void > 0"
              v-perm="'system:redeem:void'"
              link
              type="danger"
              @click="voidBatch(row)"
            >
              作废剩余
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
          @change="loadBatches"
        />
      </div>
    </div>

    <div v-perm="'system:member:grant'" class="kc-card">
      <h3>会员查询</h3>
      <el-input v-model="lookupName" placeholder="输入用户名" style="max-width: 320px" clearable @keyup.enter="lookup">
        <template #append><el-button @click="lookup">查询</el-button></template>
      </el-input>
      <el-descriptions v-if="member" :column="2" border style="margin-top: 16px">
        <el-descriptions-item label="用户">{{ member.username }}（{{ member.nickname || '—' }}）</el-descriptions-item>
        <el-descriptions-item label="档位">
          <el-tag :type="member.is_vip ? 'warning' : 'info'">{{ member.plan.name }}</el-tag>
        </el-descriptions-item>
        <el-descriptions-item label="到期">
          {{ member.expires_at ? `${fmt(member.expires_at)}（还有 ${member.days_left} 天）` : member.is_vip ? '长期' : '—' }}
        </el-descriptions-item>
        <el-descriptions-item label="存储">
          <span :class="{ danger: member.storage.over_quota }">
            {{ gb(member.storage.used_bytes) }} / {{ gb(member.storage.quota_bytes) }}
          </span>
        </el-descriptions-item>
        <el-descriptions-item label="超额宽限" :span="2">
          <template v-if="member.grace">
            {{ fmt(member.grace.purge_at) }} 清除（还有 {{ member.grace.days_left }} 天）
            <el-button link type="primary" @click="extendGrace">延长宽限期</el-button>
          </template>
          <template v-else>无</template>
        </el-descriptions-item>
      </el-descriptions>
      <el-button v-if="member" style="margin-top: 12px" @click="openGrant(member.username)">给这个用户开通 / 续期</el-button>
    </div>

    <!-- 生成兑换码 -->
    <el-dialog v-model="showCreate" title="生成兑换码" width="460px">
      <el-form label-width="90px">
        <el-form-item label="档位">
          <el-select v-model="form.plan_id" placeholder="选择 VIP 档位">
            <el-option v-for="p in vipPlans" :key="p.id" :label="p.name" :value="p.id" />
          </el-select>
        </el-form-item>
        <el-form-item label="时长">
          <el-input-number v-model="form.duration_days" :min="1" :max="3650" />
          <span class="unit">天</span>
          <el-button-group style="margin-left: 8px">
            <el-button size="small" @click="form.duration_days = 30">月</el-button>
            <el-button size="small" @click="form.duration_days = 90">季</el-button>
            <el-button size="small" @click="form.duration_days = 365">年</el-button>
          </el-button-group>
        </el-form-item>
        <el-form-item label="数量">
          <el-input-number v-model="form.count" :min="1" :max="1000" />
          <span class="unit">个（一次最多 1000）</span>
        </el-form-item>
        <el-form-item label="兑换截止">
          <el-date-picker v-model="form.expires_at" type="date" placeholder="不限" :disabled-date="(d: Date) => d < new Date()" />
        </el-form-item>
        <el-form-item label="备注">
          <el-input v-model="form.note" maxlength="128" placeholder="如：双十一活动、合作渠道 A" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="showCreate = false">取消</el-button>
        <el-button type="primary" :loading="creating" @click="create">生成</el-button>
      </template>
    </el-dialog>

    <!-- 生成结果：明文只显示这一次 -->
    <el-dialog :model-value="!!created" title="兑换码已生成" width="520px" :close-on-click-modal="false" :show-close="false">
      <template v-if="created">
        <el-alert type="warning" :closable="false" show-icon>
          明文只显示这一次（数据库只存哈希），请立即下载 CSV 或复制保存。
        </el-alert>
        <p>{{ created.plan }} · {{ created.duration_days }} 天 · {{ created.codes.length }} 个 · 批次 {{ created.batch_id }}</p>
        <el-input type="textarea" :rows="10" :model-value="created.codes.join('\n')" readonly class="codes" />
      </template>
      <template #footer>
        <el-button @click="created && copyAll(created)">复制全部</el-button>
        <el-button type="primary" @click="created && downloadCsv(created)">下载 CSV</el-button>
        <el-button @click="closeCreated">关闭</el-button>
      </template>
    </el-dialog>

    <!-- 批次明细 -->
    <el-drawer :model-value="!!detail" :title="detail ? `批次 ${detail.batch_id}` : ''" size="640px" @close="detail = null">
      <el-radio-group v-model="codeQuery.status" style="margin-bottom: 12px" @change="loadCodes">
        <el-radio-button value="">全部</el-radio-button>
        <el-radio-button value="unused">未使用</el-radio-button>
        <el-radio-button value="used">已使用</el-radio-button>
        <el-radio-button value="void">已作废</el-radio-button>
      </el-radio-group>
      <el-table :data="codes" row-key="id" size="small">
        <el-table-column label="尾号" width="80">
          <template #default="{ row }">…{{ row.tail }}</template>
        </el-table-column>
        <el-table-column label="状态" width="90">
          <template #default="{ row }">
            <el-tag :type="STATUS[row.status]?.type" size="small">{{ STATUS[row.status]?.label ?? row.status }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="used_by" label="兑换用户" min-width="110" />
        <el-table-column label="兑换时间" min-width="150">
          <template #default="{ row }">{{ fmt(row.used_at) }}</template>
        </el-table-column>
        <el-table-column label="操作" width="70">
          <template #default="{ row }">
            <el-button v-if="row.status === 'unused'" v-perm="'system:redeem:void'" link type="danger" @click="voidOne(row)">
              作废
            </el-button>
          </template>
        </el-table-column>
      </el-table>
      <div class="kc-pager">
        <el-pagination
          v-model:current-page="codeQuery.page"
          v-model:page-size="codeQuery.size"
          :total="codeTotal"
          layout="total, prev, pager, next"
          @change="loadCodes"
        />
      </div>
    </el-drawer>

    <!-- 手动开通 -->
    <el-dialog v-model="showGrant" title="手动开通 / 续期会员" width="420px">
      <el-form label-width="70px">
        <el-form-item label="用户名"><el-input v-model="grantForm.username" /></el-form-item>
        <el-form-item label="档位">
          <el-select v-model="grantForm.plan_id">
            <el-option v-for="p in vipPlans" :key="p.id" :label="p.name" :value="p.id" />
          </el-select>
        </el-form-item>
        <el-form-item label="天数">
          <el-input-number v-model="grantForm.days" :min="1" :max="3650" />
        </el-form-item>
        <p class="hint">规则同兑换码：同档位顺延；换到更高档位时，剩余天数按档位折算。</p>
      </el-form>
      <template #footer>
        <el-button @click="showGrant = false">取消</el-button>
        <el-button type="primary" @click="grant">开通</el-button>
      </template>
    </el-dialog>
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
.head {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 4px;
}
.unit {
  margin-left: 8px;
  color: var(--el-text-color-secondary);
}
.hint {
  color: var(--el-text-color-secondary);
  font-size: 12px;
  margin: 0 0 0 70px;
}
.danger {
  color: var(--el-color-danger);
}
.codes :deep(textarea) {
  font-family: ui-monospace, Menlo, monospace;
  letter-spacing: 1px;
}
</style>
