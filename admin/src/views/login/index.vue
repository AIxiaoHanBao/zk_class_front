<script setup lang="ts">
import type { FormInstance, FormRules } from 'element-plus'
import logoMark from '@/assets/logo-mark.png'
import { reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { resetRouter } from '@/router'
import { useUserStore } from '@/stores/user'

const store = useUserStore()
const router = useRouter()
const route = useRoute()
const formRef = ref<FormInstance>()
const loading = ref(false)
const form = reactive({ username: '', password: '' })
const rules: FormRules = {
  username: [{ required: true, message: '请输入用户名', trigger: 'blur' }],
  password: [{ required: true, message: '请输入密码', trigger: 'blur' }],
}

async function submit() {
  if (!(await formRef.value?.validate().catch(() => false))) return
  loading.value = true
  try {
    await store.login(form.username, form.password)
    resetRouter()
    const redirect = (route.query.redirect as string) || '/'
    await router.replace(redirect)
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <div class="page">
    <div class="panel">
      <div class="head">
        <img class="logo" :src="logoMark" alt="知序" />
        <div>
          <h1>知序 · 管理端</h1>
          <p>课程 · 用户 · 权限 · 推送</p>
        </div>
      </div>
      <el-form ref="formRef" :model="form" :rules="rules" size="large" @keyup.enter="submit">
        <el-form-item prop="username">
          <el-input v-model="form.username" placeholder="用户名" prefix-icon="User" autocomplete="username" />
        </el-form-item>
        <el-form-item prop="password">
          <el-input
            v-model="form.password"
            type="password"
            placeholder="密码"
            prefix-icon="Lock"
            show-password
            autocomplete="current-password"
          />
        </el-form-item>
        <el-button type="primary" :loading="loading" class="btn" @click="submit">登录</el-button>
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
  max-width: 380px;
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
}
.btn {
  width: 100%;
}
</style>
