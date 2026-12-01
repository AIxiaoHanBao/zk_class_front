<script setup lang="ts">
// 用户画像：只展示聚合数据（兴趣标签权重、薄弱点、学习统计、最近推送），不展示笔记原文
import { computed, ref, watch } from 'vue'
import { recoApi } from '@/api'
import type { UserProfileData } from '@/api/types'
import EChart from '@/components/EChart.vue'

const props = defineProps<{ userId: number | null; username: string }>()
const emit = defineEmits<{ close: [] }>()
const p = ref<UserProfileData | null>(null)
const loading = ref(false)
const fmt = (s: string | null) => (s ? new Date(s).toLocaleString('zh-CN', { hour12: false }) : '—')
const STATUS: Record<string, string> = { sent: '已发送', pending: '待审核', withdrawn: '已撤回', rejected: '已驳回', blocked: '已拦截' }

watch(
  () => props.userId,
  async (id) => {
    p.value = null
    if (!id) return
    loading.value = true
    try {
      p.value = await recoApi.profile(id)
    } finally {
      loading.value = false
    }
  },
)

const top = computed(() =>
  Object.entries(p.value?.tags ?? {})
    .filter(([, v]) => v > 0)
    .slice(0, 8),
)
const chart = computed(() => {
  const t = top.value
  if (t.length >= 3) {
    const max = Math.max(...t.map(([, v]) => v))
    return {
      tooltip: {},
      radar: { indicator: t.map(([k]) => ({ name: k, max: Math.ceil(max) })), radius: '62%' },
      series: [{ type: 'radar', data: [{ value: t.map(([, v]) => Number(v.toFixed(2))), name: '兴趣权重' }], areaStyle: { opacity: 0.2 } }],
    }
  }
  return {
    tooltip: {},
    grid: { left: 80, right: 20, top: 10, bottom: 20 },
    xAxis: { type: 'value' },
    yAxis: { type: 'category', data: t.map(([k]) => k) },
    series: [{ type: 'bar', data: t.map(([, v]) => Number(v.toFixed(2))), itemStyle: { color: '#3d7bf7' } }],
  }
})
</script>

<template>
  <el-drawer :model-value="!!userId" :title="`用户画像 · ${username}`" size="560px" @close="emit('close')">
    <div v-loading="loading">
      <template v-if="p">
        <el-descriptions :column="2" border size="small">
          <el-descriptions-item label="近 7 天学习">{{ p.stats.minutes_7d }} 分钟</el-descriptions-item>
          <el-descriptions-item label="近 30 天学习">{{ p.stats.minutes_30d }} 分钟</el-descriptions-item>
          <el-descriptions-item label="30 天活跃天数">{{ p.stats.active_days_30 }} 天</el-descriptions-item>
          <el-descriptions-item label="拖延指数">{{ p.stats.procrastination ?? '暂无' }}</el-descriptions-item>
          <el-descriptions-item label="在学课程">{{ p.stats.courses }} 门</el-descriptions-item>
          <el-descriptions-item label="最近活跃">{{ fmt(p.stats.last_active) }}</el-descriptions-item>
          <el-descriptions-item label="个性化推荐">{{ p.allow_personalized_push ? '已同意' : '未同意' }}</el-descriptions-item>
          <el-descriptions-item label="AI 分析">{{ p.allow_ai_analysis ? '已同意' : '未同意' }}</el-descriptions-item>
        </el-descriptions>

        <h4>兴趣标签</h4>
        <EChart v-if="top.length" :option="chart" height="260px" />
        <p v-else class="muted">还没有足够的学习行为</p>

        <h4>薄弱点（疑问集中的地方）</h4>
        <el-table :data="p.weak" size="small" empty-text="没有疑问标记">
          <el-table-column label="课时" min-width="220">
            <template #default="{ row }">{{ row.course }} · {{ row.item }}</template>
          </el-table-column>
          <el-table-column prop="questions" label="疑问" width="70" />
          <el-table-column label="回看" width="70"><template #default="{ row }">{{ row.rewatch ?? 0 }}</template></el-table-column>
        </el-table>

        <h4>最近推送</h4>
        <el-table :data="p.pushes" size="small" empty-text="没有推送">
          <el-table-column prop="title" label="推送" min-width="200" show-overflow-tooltip />
          <el-table-column label="状态" width="80"><template #default="{ row }">{{ STATUS[row.status] ?? row.status }}</template></el-table-column>
          <el-table-column label="效果" width="90">
            <template #default="{ row }">{{ row.dismissed_at ? '不感兴趣' : row.opened_at ? '已打开' : '—' }}</template>
          </el-table-column>
        </el-table>
        <p class="muted">画像计算于 {{ fmt(p.computed_at) }}（10 分钟内的查看会用缓存）</p>
      </template>
    </div>
  </el-drawer>
</template>

<style scoped>
h4 {
  margin: 20px 0 8px;
}
.muted {
  color: var(--kc-muted);
  font-size: 12px;
}
</style>
