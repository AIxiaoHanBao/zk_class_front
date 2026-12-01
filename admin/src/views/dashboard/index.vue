<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { recoApi } from '@/api'
import type { Dashboard } from '@/api/types'
import EChart from '@/components/EChart.vue'
import { useUserStore } from '@/stores/user'

const store = useUserStore()
const me = computed(() => store.me)
const d = ref<Dashboard | null>(null)
const error = ref('')
const pct = (v: number) => `${Math.round(v * 100)}%`
const STRATEGY: Record<string, string> = { course: '课程推荐', method: '学习方法', manual: '手动推送' }

onMounted(async () => {
  if (!store.hasPerm('dashboard:view')) return
  try {
    d.value = await recoApi.dashboard()
  } catch (e) {
    error.value = String(e)
  }
})

const trendOption = computed(() => {
  const t = d.value?.trend ?? []
  return {
    tooltip: { trigger: 'axis' },
    legend: { data: ['学习时长（分钟）', '活跃人数'], top: 0, right: 0 },
    grid: { left: 48, right: 48, top: 48, bottom: 28 },
    xAxis: { type: 'category', data: t.map((x) => x.date.slice(5)) },
    yAxis: [
      { type: 'value', name: '分钟' },
      { type: 'value', name: '人', minInterval: 1 },
    ],
    series: [
      { name: '学习时长（分钟）', type: 'bar', data: t.map((x) => x.minutes), itemStyle: { color: '#3d7bf7' } },
      { name: '活跃人数', type: 'line', yAxisIndex: 1, data: t.map((x) => x.active), itemStyle: { color: '#16a6a0' } },
    ],
  }
})

const procrastOption = computed(() => {
  const p = d.value?.procrastination ?? {}
  return {
    tooltip: { trigger: 'item' },
    legend: { bottom: 0 },
    series: [
      {
        type: 'pie',
        radius: ['45%', '70%'],
        data: [
          { name: '很自律（0-29）', value: p['0-29'] ?? 0, itemStyle: { color: '#4caf7a' } },
          { name: '偶尔拖延（30-59）', value: p['30-59'] ?? 0, itemStyle: { color: '#f2b33d' } },
          { name: '拖延较多（60+）', value: p['60-100'] ?? 0, itemStyle: { color: '#ef6c5a' } },
        ],
      },
    ],
  }
})
</script>

<template>
  <div v-if="me" class="grid">
    <div class="kc-card hello">
      <h2>你好，{{ store.displayName }}</h2>
      <p>
        角色：{{ me.roles.join('、') || '无' }}
        <template v-if="d">
          　数据范围：{{
            me.tenant.current
              ? d.scope === 'class'
                ? `${me.tenant.current.name} · 我的班级学生`
                : d.scope === 'self'
                  ? '仅自己'
                  : `${me.tenant.current.name}全校`
              : d.scope === 'all'
                ? '全平台用户'
                : d.scope === 'class'
                  ? '我的班级学生'
                  : '仅自己'
          }}
        </template>
      </p>
    </div>

    <template v-if="d">
      <div class="kc-card stat">
        <span class="label">用户数</span>
        <span class="value">{{ d.users }}</span>
      </div>
      <div class="kc-card stat">
        <span class="label">今日活跃 / 近 7 天活跃</span>
        <span class="value">{{ d.dau }} <small>/ {{ d.wau }}</small></span>
      </div>
      <div class="kc-card stat">
        <span class="label">完课率</span>
        <span class="value">{{ pct(d.completion_rate) }}</span>
        <span class="sub">学完 {{ d.courses_finished }} / 加入 {{ d.courses_joined }} 门次，完成课时 {{ d.items_done }}</span>
      </div>
      <div class="kc-card stat">
        <span class="label">近 14 天学习时长</span>
        <span class="value">{{ Math.round(d.trend.reduce((a, x) => a + x.minutes, 0) / 60) }} <small>小时</small></span>
      </div>

      <div class="kc-card wide">
        <h3>学习趋势（近 14 天）</h3>
        <EChart :option="trendOption" />
      </div>
      <div class="kc-card half">
        <h3>拖延分布</h3>
        <EChart :option="procrastOption" height="260px" />
      </div>
      <div class="kc-card half">
        <h3>热门课程（近 30 天）</h3>
        <el-table :data="d.popular" size="small" empty-text="暂无数据">
          <el-table-column prop="title" label="课程" min-width="160" show-overflow-tooltip />
          <el-table-column prop="joins" label="新加入" width="80" />
          <el-table-column prop="minutes" label="学习分钟" width="90" />
        </el-table>
      </div>
      <div class="kc-card half">
        <h3>普遍薄弱点（近 60 天疑问最多）</h3>
        <el-table :data="d.weak" size="small" empty-text="暂无数据">
          <el-table-column label="课时" min-width="180" show-overflow-tooltip>
            <template #default="{ row }">{{ row.course }} · {{ row.item }}</template>
          </el-table-column>
          <el-table-column prop="users" label="人数" width="70" />
          <el-table-column prop="questions" label="疑问" width="70" />
        </el-table>
      </div>
      <div v-if="d.push" class="kc-card half">
        <h3>推送效果（近 30 天）</h3>
        <el-table :data="Object.entries(d.push.by_strategy)" size="small" empty-text="还没有推送">
          <el-table-column label="类型" min-width="100">
            <template #default="{ row }">{{ STRATEGY[row[0]] ?? row[0] }}</template>
          </el-table-column>
          <el-table-column label="发出" width="70"><template #default="{ row }">{{ row[1].sent }}</template></el-table-column>
          <el-table-column label="打开率" width="80"><template #default="{ row }">{{ pct(row[1].open_rate) }}</template></el-table-column>
          <el-table-column label="转化率" width="80"><template #default="{ row }">{{ pct(row[1].convert_rate) }}</template></el-table-column>
        </el-table>
        <p v-if="d.push.pending" class="pending">有 {{ d.push.pending }} 条推送待审核</p>
      </div>
    </template>
    <div v-else-if="error" class="kc-card hello"><p>{{ error }}</p></div>
  </div>
</template>

<style scoped>
.grid {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 16px;
}
@media (max-width: 1100px) {
  .grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
.hello,
.wide {
  grid-column: 1 / -1;
}
.half {
  grid-column: span 2;
}
h2,
h3 {
  margin: 0 0 8px;
}
p {
  margin: 0;
  color: var(--kc-muted);
}
.stat {
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.label,
.sub {
  color: var(--kc-muted);
  font-size: 13px;
}
.value {
  font-size: 28px;
  font-weight: 600;
  color: var(--kc-primary);
}
.value small {
  font-size: 14px;
  color: var(--kc-muted);
}
.pending {
  margin-top: 8px;
  color: var(--el-color-warning);
}
</style>
