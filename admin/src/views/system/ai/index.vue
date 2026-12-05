<script setup lang="ts">
import { ElMessage, ElMessageBox } from 'element-plus'
import { onMounted, reactive, ref } from 'vue'
import { aiSettingApi } from '@/api'
import type { AiMode, AiSetting, AiTestResult } from '@/api/types'

interface FormState {
  mode: AiMode
  base_url: string
  model: string
  api_key: string // 留空 = 不修改已保存的 Key
  clearKey: boolean
  options: Record<string, string>
}

const settings = ref<AiSetting[]>([])
const forms = reactive<Record<string, FormState>>({})
const testing = reactive<Record<string, boolean>>({})
const saving = reactive<Record<string, boolean>>({})
const results = reactive<Record<string, AiTestResult | null>>({})
const loading = ref(false)

// 常用接入方式示例，点一下填进表单
const PRESETS: Record<string, { label: string; mode: AiMode; base_url: string; model: string }[]> = {
  llm: [
    { label: 'DeepSeek', mode: 'api', base_url: 'https://api.deepseek.com/v1', model: 'deepseek-chat' },
    { label: '通义千问', mode: 'api', base_url: 'https://dashscope.aliyuncs.com/compatible-mode/v1', model: 'qwen-plus' },
    { label: 'OpenAI', mode: 'api', base_url: 'https://api.openai.com/v1', model: 'gpt-4o-mini' },
    { label: '远端 Ollama', mode: 'remote', base_url: 'http://远端服务器:11434/v1', model: 'qwen2.5:7b' },
  ],
  asr: [
    { label: '本服务器 Whisper', mode: 'local', base_url: '', model: 'small' },
    { label: 'OpenAI Whisper', mode: 'api', base_url: 'https://api.openai.com/v1', model: 'whisper-1' },
    { label: '远端 Whisper 服务', mode: 'remote', base_url: 'http://远端服务器:8001/v1', model: 'Systran/faster-whisper-large-v3' },
  ],
  embedding: [
    { label: '远端 bge-m3', mode: 'remote', base_url: 'http://远端服务器:8080/v1', model: 'BAAI/bge-m3' },
    { label: '通义 text-embedding-v3', mode: 'api', base_url: 'https://dashscope.aliyuncs.com/compatible-mode/v1', model: 'text-embedding-v3' },
  ],
}

const MODE_HINT: Record<AiMode, string> = {
  none: '不启用这项能力，相关功能会提示「未配置」。',
  local: '直接在后端服务器上运行模型（目前只有语音识别支持）。第一次使用会下载模型。',
  remote: '我们自己部署在远端服务器 Docker 里的模型服务，填服务地址（OpenAI 兼容接口），通常不需要 Key。',
  api: '第三方模型服务，填接口地址、API Key 和模型名（OpenAI 兼容接口）。',
}

function toForm(s: AiSetting): FormState {
  return {
    mode: s.mode === 'fake' ? 'none' : s.mode,
    base_url: s.base_url,
    model: s.model,
    api_key: '',
    clearKey: false,
    options: { ...s.options },
  }
}

async function load() {
  loading.value = true
  try {
    settings.value = await aiSettingApi.list()
    for (const s of settings.value) forms[s.capability] = toForm(s)
  } finally {
    loading.value = false
  }
}

function payload(cap: string) {
  const f = forms[cap]!
  return {
    mode: f.mode,
    base_url: f.base_url.trim(),
    model: f.model.trim(),
    // 填了新 Key 就用新的；勾了「清空」传空字符串；都没有就不传（保留原来的）
    api_key: f.api_key.trim() ? f.api_key.trim() : f.clearKey ? '' : undefined,
    // 本服务器运行：设备等都要；接口方式只保留语音识别的「高精度模型」
    options:
      f.mode === 'local'
        ? f.options
        : cap === 'asr' && f.options.hq_model?.trim()
          ? { hq_model: f.options.hq_model.trim() }
          : {},
  }
}

function applyPreset(cap: string, p: { mode: AiMode; base_url: string; model: string }) {
  Object.assign(forms[cap]!, { mode: p.mode, base_url: p.base_url, model: p.model })
  results[cap] = null
}

async function test(cap: string) {
  testing[cap] = true
  results[cap] = null
  try {
    results[cap] = await aiSettingApi.test(cap, payload(cap))
  } finally {
    testing[cap] = false
  }
}

async function save(s: AiSetting) {
  saving[s.capability] = true
  try {
    const out = await aiSettingApi.save(s.capability, payload(s.capability))
    Object.assign(s, out)
    forms[s.capability] = toForm(out)
    ElMessage.success('已保存，约 15 秒内生效')
  } finally {
    saving[s.capability] = false
  }
}

async function reset(s: AiSetting) {
  await ElMessageBox.confirm(`「${s.name}」恢复为服务器配置文件里的默认设置？`, '恢复默认', { type: 'warning' })
  const out = await aiSettingApi.reset(s.capability)
  Object.assign(s, out)
  forms[s.capability] = toForm(out)
  results[s.capability] = null
  ElMessage.success('已恢复默认')
}

onMounted(load)
</script>

<template>
  <div v-loading="loading" class="ai-page">
    <el-alert
      type="info"
      :closable="false"
      show-icon
      title="这里的设置只有超级管理员能看到。保存后约 15 秒内生效，不需要重启服务；API Key 加密保存，页面上只显示末四位。"
    />

    <div v-for="s in settings" :key="s.capability" class="kc-card ai-card">
      <div class="head">
        <div>
          <h3>{{ s.name }}</h3>
          <div class="state">
            <el-tag :type="s.enabled ? 'success' : 'info'" size="small" round>{{ s.enabled ? '已启用' : '未启用' }}</el-tag>
            <span class="muted">{{ s.source === 'db' ? '后台设置' : '使用服务器配置文件的默认值' }}</span>
          </div>
        </div>
        <div class="presets">
          <span class="muted">快速填写：</span>
          <el-button v-for="p in PRESETS[s.capability]" :key="p.label" size="small" @click="applyPreset(s.capability, p)">
            {{ p.label }}
          </el-button>
        </div>
      </div>

      <el-form v-if="forms[s.capability]" label-width="96px" class="form">
        <el-form-item label="接入方式">
          <el-radio-group v-model="forms[s.capability]!.mode">
            <el-radio-button v-for="m in s.modes" :key="m.value" :value="m.value">{{ m.label }}</el-radio-button>
          </el-radio-group>
          <div class="hint">{{ MODE_HINT[forms[s.capability]!.mode] }}</div>
        </el-form-item>

        <template v-if="forms[s.capability]!.mode === 'local'">
          <el-form-item label="模型">
            <el-select v-model="forms[s.capability]!.model" style="width: 240px">
              <el-option v-for="m in ['tiny', 'base', 'small', 'medium', 'large-v3']" :key="m" :value="m" :label="m" />
            </el-select>
            <div class="hint">越大越准、越慢：small 在 CPU 上约 5 倍速；large-v3 中文明显更准，建议配合 GPU。</div>
          </el-form-item>
          <el-form-item label="高精度模型">
            <el-select v-model="forms[s.capability]!.options.hq_model" clearable placeholder="和上面相同" style="width: 240px">
              <el-option v-for="m in ['medium', 'large-v3']" :key="m" :value="m" :label="m" />
            </el-select>
            <div class="hint">用户选「高精度」生成 / 重新识别字幕时用（点数翻倍），同时加大搜索宽度；不选就用上面的模型。</div>
          </el-form-item>
          <el-form-item label="运行设备">
            <el-radio-group v-model="forms[s.capability]!.options.device">
              <el-radio value="cpu">CPU</el-radio>
              <el-radio value="cuda">NVIDIA GPU</el-radio>
            </el-radio-group>
          </el-form-item>
        </template>

        <template v-if="forms[s.capability]!.mode === 'remote' || forms[s.capability]!.mode === 'api'">
          <el-form-item label="服务地址">
            <el-input v-model="forms[s.capability]!.base_url" placeholder="https://api.example.com/v1" />
          </el-form-item>
          <el-form-item label="模型名">
            <el-input v-model="forms[s.capability]!.model" placeholder="如 deepseek-chat" style="width: 320px" />
          </el-form-item>
          <el-form-item v-if="s.capability === 'asr'" label="高精度模型">
            <el-input v-model="forms[s.capability]!.options.hq_model" placeholder="可选，如 whisper-large-v3" style="width: 320px" />
            <div class="hint">填了才能让用户选「高精度」识别字幕（点数翻倍）。</div>
          </el-form-item>
          <el-form-item label="API Key">
            <el-input
              v-model="forms[s.capability]!.api_key"
              type="password"
              show-password
              autocomplete="off"
              :placeholder="s.has_api_key ? `已保存 ${s.api_key_masked}，留空表示不修改` : forms[s.capability]!.mode === 'remote' ? '自己部署的服务一般不需要' : '必填'"
              style="width: 420px"
            />
            <el-checkbox v-if="s.has_api_key" v-model="forms[s.capability]!.clearKey" class="clear">清空已保存的 Key</el-checkbox>
          </el-form-item>
        </template>

        <el-form-item>
          <el-button v-perm="'system:ai:update'" :loading="testing[s.capability]" @click="test(s.capability)">测试连接</el-button>
          <el-button v-perm="'system:ai:update'" type="primary" :loading="saving[s.capability]" @click="save(s)">保存</el-button>
          <el-button v-if="s.source === 'db'" v-perm="'system:ai:update'" link @click="reset(s)">恢复默认</el-button>
        </el-form-item>
        <el-alert
          v-if="results[s.capability]"
          :type="results[s.capability]!.ok ? 'success' : 'error'"
          :closable="false"
          show-icon
          :title="(results[s.capability]!.ok ? '连接成功：' : '连接失败：') + results[s.capability]!.message"
          :description="`耗时 ${results[s.capability]!.latency_ms} ms`"
        />
      </el-form>
    </div>
  </div>
</template>

<style scoped>
.ai-page {
  display: flex;
  flex-direction: column;
  gap: 16px;
}
.ai-card .head {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  justify-content: space-between;
  align-items: flex-start;
  margin-bottom: 12px;
}
h3 {
  margin: 0 0 6px;
  font-size: 16px;
}
.state {
  display: flex;
  gap: 8px;
  align-items: center;
}
.muted {
  color: var(--kc-muted);
  font-size: 12px;
}
.presets {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  align-items: center;
}
.presets .el-button {
  margin: 0;
}
.form {
  max-width: 760px;
}
.hint {
  width: 100%;
  color: var(--kc-muted);
  font-size: 12px;
  line-height: 1.5;
  margin-top: 4px;
}
.clear {
  margin-left: 12px;
}
</style>
