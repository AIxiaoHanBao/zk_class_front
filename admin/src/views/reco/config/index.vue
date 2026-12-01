<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { onMounted, ref } from 'vue'
import { recoApi } from '@/api'
import type { RecoConfig } from '@/api/types'

const cfg = ref<RecoConfig | null>(null)
const defaults = ref<RecoConfig | null>(null)
const saving = ref(false)
const isSchool = ref(false)

const WEIGHTS: [string, string][] = [
  ['done', '完成课时'],
  ['key', '打「重点」标记'],
  ['question', '打「疑问」标记（同时计入薄弱点）'],
  ['note', '写笔记（× log₂(1 + 字数/50)）'],
  ['study', '学习时长（每半小时）'],
  ['join', '加入课程'],
  ['push_open', '推送被点开'],
  ['push_dismiss', '推送被忽略（不感兴趣）'],
  ['rewatch', '视频回看一段（2 次回看计 1 个薄弱点）'],
]

async function load() {
  const r = await recoApi.config()
  cfg.value = JSON.parse(JSON.stringify(r.config))
  defaults.value = r.defaults
  isSchool.value = !!r.tenant
}

async function save() {
  if (!cfg.value) return
  saving.value = true
  try {
    const r = await recoApi.saveConfig(cfg.value)
    cfg.value = JSON.parse(JSON.stringify(r.config))
    ElMessage.success('已保存，下一次画像计算和推荐就按新的系数')
  } finally {
    saving.value = false
  }
}

async function reset() {
  await ElMessageBox.confirm('恢复成默认系数？保存后生效。', '恢复默认')
  cfg.value = JSON.parse(JSON.stringify(defaults.value))
}

onMounted(load)
</script>

<template>
  <div v-if="cfg" class="wrap">
    <el-alert
      v-if="isSchool"
      type="info"
      show-icon
      :closable="false"
      title="正在编辑本校的推荐与推送配置：没改的项沿用平台，「恢复默认」= 恢复成平台的配置"
    />
    <div class="kc-card">
      <h3>行为权重</h3>
      <p class="hint">兴趣权重 W(用户, 标签) = Σ 行为权重 × 量 × e^(−ln2 · 天数 / 半衰期)，行为带上课程的标签和分类。负数表示减分。</p>
      <el-form label-width="260px" style="max-width: 620px">
        <el-form-item v-for="[k, label] in WEIGHTS" :key="k" :label="label">
          <el-input-number v-model="cfg.weights[k]" :step="0.1" :precision="1" :min="-5" :max="10" />
          <span class="def">默认 {{ defaults?.weights[k] }}</span>
        </el-form-item>
        <el-form-item label="时间衰减半衰期（天）">
          <el-input-number v-model="cfg.half_life_days" :min="0.5" :max="365" :step="1" />
          <span class="def">默认 {{ defaults?.half_life_days }}</span>
        </el-form-item>
        <el-form-item label="只看最近多少天的行为">
          <el-input-number v-model="cfg.window_days" :min="7" :max="730" :step="30" />
        </el-form-item>
      </el-form>
    </div>

    <div class="kc-card">
      <h3>推荐排序</h3>
      <p class="hint">得分 = α·兴趣匹配 + β·薄弱点补强 + γ·热度（各项 0~1）。已加入、近期推过的课程不推；低于最低分不推。</p>
      <el-form label-width="260px" style="max-width: 620px">
        <el-form-item label="α 兴趣匹配"><el-input-number v-model="cfg.rank.alpha" :step="0.1" :precision="1" :min="0" :max="5" /></el-form-item>
        <el-form-item label="β 薄弱点补强"><el-input-number v-model="cfg.rank.beta" :step="0.1" :precision="1" :min="0" :max="5" /></el-form-item>
        <el-form-item label="γ 热度"><el-input-number v-model="cfg.rank.gamma" :step="0.1" :precision="1" :min="0" :max="5" /></el-form-item>
        <el-form-item label="最低推荐分"><el-input-number v-model="cfg.rank.min_score" :step="0.05" :precision="2" :min="0" :max="5" /></el-form-item>
      </el-form>
    </div>

    <div class="kc-card">
      <h3>推送限制与策略</h3>
      <el-form label-width="260px" style="max-width: 620px">
        <el-form-item label="每人每天最多（自动推送）"><el-input-number v-model="cfg.push.daily_limit" :min="0" :max="20" /></el-form-item>
        <el-form-item label="每人每周最多"><el-input-number v-model="cfg.push.weekly_limit" :min="0" :max="20" /></el-form-item>
        <el-form-item label="同一课程多少天内不重复推"><el-input-number v-model="cfg.push.dedup_days" :min="1" :max="365" /></el-form-item>
        <el-form-item label="只在用户当地这些时间推送">
          <el-input-number v-model="cfg.push.hours[0]" :min="0" :max="23" />
          <span class="unit">点 到</span>
          <el-input-number v-model="cfg.push.hours[1]" :min="1" :max="24" />
          <span class="unit">点</span>
        </el-form-item>
      </el-form>
      <el-table :data="Object.entries(cfg.strategies)" style="max-width: 620px">
        <el-table-column label="策略" min-width="140"><template #default="{ row }">{{ row[1].name }}</template></el-table-column>
        <el-table-column label="启用" width="100">
          <template #default="{ row }"><el-switch v-model="cfg.strategies[row[0]].enabled" /></template>
        </el-table-column>
        <el-table-column label="人工审核后再发" width="160">
          <template #default="{ row }"><el-switch v-model="cfg.strategies[row[0]].review" :disabled="!cfg.strategies[row[0]].enabled" /></template>
        </el-table-column>
      </el-table>
      <p class="hint" style="margin-top: 8px">只推给同意了「接收个性化推荐」的用户；用户设置的免打扰时段不推；手动推送不占每日 / 每周额度。</p>
    </div>

    <div class="actions">
      <el-button @click="reset">恢复默认</el-button>
      <el-button type="primary" :loading="saving" @click="save">保存</el-button>
    </div>
  </div>
</template>

<style scoped>
.wrap {
  display: grid;
  gap: 16px;
}
h3 {
  margin: 0 0 6px;
}
.hint {
  margin: 0 0 12px;
  color: var(--kc-muted);
  font-size: 13px;
}
.def,
.unit {
  margin-left: 10px;
  color: var(--kc-muted);
  font-size: 12px;
}
.actions {
  display: flex;
  justify-content: flex-end;
  gap: 8px;
}
</style>
