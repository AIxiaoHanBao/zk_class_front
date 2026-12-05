<script setup lang="ts">
// 第一次登录（批量导入 / 管理员重置的初始密码）：先改密码，改完才能进管理端
import type { FormInstance, FormRules } from 'element-plus'
import { ElMessage } from 'element-plus'
import { reactive, ref } from 'vue'
import logoMark from '@/assets/logo-mark.png'
import { authApi } from '@/api'
import { resetRouter } from '@/router'
import { useUserStore } from '@/stores/user'
import { tokenStore } from '@/utils/token'

const store = useUserStore()
const formRef = ref<FormInstance>()
const loading = ref(false)
const form = reactive({ old: '', pwd: '', again: '' })
const rules: FormRules = {
  old: [{ required: true, message: '请输入初始密码', trigger: 'blur' }],
  pwd: [
    { required: true, message: '请输入新密码', trigger: 'blur' },
    { min: 8, max: 64, message: '密码长度 8–64 位', trigger: 'blur' },
    {
      validator: (_r, v: string, cb) => cb(v && v === form.old ? new Error('新密码不能和初始密码一样') : undefined),
      trigger: 'blur',
    },
  ],
  again: [
    {
      validator: (_r, v: string, cb) => cb(v !== form.pwd ? new Error('两次输入的密码不一样') : undefined),
      trigger: 'blur',
    },
  ],
}

async function submit() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  loading.value = true
  try {
    const t = await authApi.changePassword(form.old, form.pwd)
    tokenStore.set(t.access_token, t.refresh_token)
    ElMessage.success('密码已修改')
    resetRouter()
    location.replace('/') // 重新加载菜单
  } finally {
    loading.value = false
  }
}

function logout() {
  store.logout()
  resetRouter()
  location.replace('/login')
}
</script>

<template>
  <div class="page">
    <div class="panel">
      <div class="head">
        <img class="logo" :src="logoMark" alt="知序" />
        <div>
          <h1>设置新密码</h1>
          <p>{{ store.me?.user.nickname || store.me?.user.username }}，你现在用的是初始密码，请先改成只有你知道的密码。</p>
        </div>
      </div>
      <el-form ref="formRef" :model="form" :rules="rules" size="large" @keyup.enter="submit">
        <el-form-item prop="old">
          <el-input v-model="form.old" type="password" placeholder="初始密码" prefix-icon="Lock" show-password />
        </el-form-item>
        <el-form-item prop="pwd">
          <el-input
            v-model="form.pwd"
            type="password"
            placeholder="新密码（8–64 位）"
            prefix-icon="Key"
            show-password
            autocomplete="new-password"
          />
        </el-form-item>
        <el-form-item prop="again">
          <el-input
            v-model="form.again"
            type="password"
            placeholder="再输一次新密码"
            prefix-icon="Key"
            show-password
            autocomplete="new-password"
          />
        </el-form-item>
        <el-button type="primary" :loading="loading" class="btn" @click="submit">确定</el-button>
        <el-button link class="out" @click="logout">换个账号登录</el-button>
      </el-form>
    </div>
  </div>
</template>

<style scoped>
.page {
  min-height: 100%;
  display: grid;
  place-items: center;
  padding: 16px;
  background:
    radial-gradient(circle at 15% 15%, rgba(21, 101, 224, 0.12) 0, transparent 45%),
    radial-gradient(circle at 85% 85%, rgba(51, 207, 245, 0.14) 0, transparent 45%),
    var(--kc-bg);
}
.panel {
  width: 100%;
  max-width: 400px;
  background: var(--kc-surface);
  border: 1px solid var(--kc-border);
  border-radius: 20px;
  padding: 32px 28px 24px;
  box-shadow: 0 12px 36px rgba(11, 58, 140, 0.1);
}
.head {
  display: flex;
  gap: 14px;
  align-items: center;
  margin-bottom: 24px;
}
.logo {
  width: 56px;
  height: 56px;
  object-fit: contain;
  flex: none;
}
h1 {
  font-size: 20px;
  margin: 0;
  color: var(--kc-navy);
}
html.dark h1 {
  color: var(--kc-text);
}
p {
  margin: 4px 0 0;
  color: var(--kc-muted);
  font-size: 13px;
  line-height: 1.5;
}
.btn {
  width: 100%;
}
.out {
  display: block;
  margin: 12px auto 0;
}
</style>
