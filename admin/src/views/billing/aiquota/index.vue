<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { billingApi } from '@/api'
import type { BalanceRow, CostRow } from '@/api/types'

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

onMounted(() => {
  loadCosts()
  loadBalances()
})
</script>

<template>
  <div class="wrap">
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
      <h3>本月用户额度</h3>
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
.wrap {
  display: grid;
  gap: 16px;
}
h3 {
  margin: 0 0 12px;
}
</style>
