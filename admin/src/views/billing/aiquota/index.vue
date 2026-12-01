<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { billingApi } from '@/api'
import type { BalanceRow, CostRow, SchoolPool } from '@/api/types'

const UNITS: Record<string, string> = { per_call: '每次', per_10min: '每 10 分钟视频', per_image: '每张图' }

const costs = ref<CostRow[]>([])
const balances = ref<BalanceRow[]>([])
const total = ref(0)
const query = reactive({ page: 1, size: 20 })

async function loadCosts() {
  costs.value = await billingApi.costs()
}
async function loadBalances() {
  const r = await billingApi.balances(query)
  balances.value = r.items
  total.value = r.total
}

async function editCost(c: CostRow) {
  const { value } = await ElMessageBox.prompt(`「${c.name}」消耗点数（${UNITS[c.unit] ?? c.unit}）`, '修改点数', {
    inputValue: String(c.points),
    inputPattern: /^\d+$/,
    inputErrorMessage: '请输入非负整数',
  })
  await billingApi.updateCost(c.id, Number(value))
  ElMessage.success('已保存')
  loadCosts()
}

async function adjust(b: BalanceRow) {
  const { value: delta } = await ElMessageBox.prompt(`给「${b.username}」本月调整点数（负数为扣减）`, '调整额度', {
    inputPattern: /^-?\d+$/,
    inputErrorMessage: '请输入整数',
  })
  const { value: reason } = await ElMessageBox.prompt('调整原因（会记录在操作日志）', '调整额度', {
    inputPattern: /\S/,
    inputErrorMessage: '请填写原因',
  })
  await billingApi.adjust(b.user_id, Number(delta), reason)
  ElMessage.success('已调整')
  loadBalances()
}

// 学校里：本校的 AI 点数池
const pool = ref<SchoolPool | null>(null)
const costName = (a: string) => costs.value.find((c) => c.action === a)?.name ?? a

onMounted(async () => {
  loadCosts()
  loadBalances()
  pool.value = await billingApi.pool()
})
</script>

<template>
  <div class="wrap">
    <div v-if="pool" class="kc-card">
      <h3>{{ pool.school }} · AI 点数池</h3>
      <template v-if="pool.enabled">
        <div class="pool">
          <el-progress
            type="dashboard"
            :percentage="pool.total ? Math.min(100, Math.round((pool.used / pool.total) * 100)) : 100"
            :status="pool.remaining <= 0 ? 'exception' : undefined"
          >
            <template #default>
              <div class="big">{{ pool.remaining }}</div>
              <div class="muted">剩余 / 共 {{ pool.total }} 点</div>
            </template>
          </el-progress>
          <div class="pool-tables">
            <el-table :data="pool.by_user" size="small" max-height="260" empty-text="还没有人用过">
              <el-table-column label="成员" min-width="120">
                <template #default="{ row }">{{ row.nickname || row.username }}</template>
              </el-table-column>
              <el-table-column prop="calls" label="次数" width="70" />
              <el-table-column prop="points" label="点数" width="80" />
            </el-table>
            <el-table :data="pool.by_action" size="small" max-height="260" empty-text="—">
              <el-table-column label="功能" min-width="140">
                <template #default="{ row }">{{ costName(row.action) }}</template>
              </el-table-column>
              <el-table-column prop="calls" label="次数" width="70" />
              <el-table-column prop="points" label="点数" width="80" />
            </el-table>
          </div>
        </div>
        <p class="muted">本校成员在学校里用 AI 扣这里的点数；用完后请联系平台续充。</p>
      </template>
      <p v-else class="muted">本校没有开启 AI 点数池，成员用 AI 扣各自的个人点数。需要统一采购请联系平台。</p>
    </div>
    <div class="kc-card">
      <h3>AI 操作定价</h3>
      <el-table :data="costs" row-key="id">
        <el-table-column prop="name" label="操作" min-width="220" />
        <el-table-column prop="action" label="标识" min-width="140" />
        <el-table-column label="点数" width="160">
          <template #default="{ row }">{{ row.points }} 点 / {{ UNITS[row.unit] ?? row.unit }}</template>
        </el-table-column>
        <el-table-column v-if="$perm('system:aiquota:update')" label="操作" width="90">
          <template #default="{ row }">
            <el-button v-perm="'system:aiquota:update'" link type="primary" @click="editCost(row)">修改</el-button>
          </template>
        </el-table-column>
      </el-table>
    </div>

    <div class="kc-card">
      <h3>{{ pool ? '本校成员的个人额度（本月）' : '本月用户额度' }}</h3>
      <el-table :data="balances" row-key="user_id">
        <el-table-column prop="username" label="用户" min-width="120" />
        <el-table-column prop="nickname" label="昵称" min-width="110" />
        <el-table-column prop="granted" label="会员赠送" width="100" />
        <el-table-column prop="bonus" label="额外/调整" width="100" />
        <el-table-column prop="used" label="已用" width="90" />
        <el-table-column prop="remaining" label="剩余" width="90" />
        <el-table-column v-if="$perm('system:aiquota:adjust')" label="操作" width="100">
          <template #default="{ row }">
            <el-button v-perm="'system:aiquota:adjust'" link type="primary" @click="adjust(row)">调整</el-button>
          </template>
        </el-table-column>
      </el-table>
      <div class="kc-pager">
        <el-pagination
          v-model:current-page="query.page"
          v-model:page-size="query.size"
          :total="total"
          layout="total, prev, pager, next"
          @change="loadBalances"
        />
      </div>
    </div>
  </div>
</template>

<style scoped>
.pool {
  display: flex;
  gap: 24px;
  align-items: flex-start;
  flex-wrap: wrap;
}
.pool-tables {
  flex: 1;
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
  gap: 16px;
}
.big {
  font-size: 26px;
  font-weight: 600;
}
.muted {
  color: var(--kc-muted);
  font-size: 12px;
}
.wrap {
  display: grid;
  gap: 16px;
}
h3 {
  margin: 0 0 12px;
}
</style>
