import * as Icons from '@element-plus/icons-vue'
import ElementPlus from 'element-plus'
import zhCn from 'element-plus/es/locale/lang/zh-cn'
import 'element-plus/dist/index.css'
import 'element-plus/theme-chalk/dark/css-vars.css'
import { createPinia } from 'pinia'
import { createApp } from 'vue'
import App from './App.vue'
import { vPerm } from './directives/perm'
import { router } from './router'
import { useUserStore } from './stores/user'
import './styles/theme.css'

const app = createApp(App)
// 模板里判断权限：:disabled="!$perm('system:user:update')"
app.config.globalProperties.$perm = (p: string | string[]) => useUserStore().hasPerm(p)
// 注册全部图标，菜单的 icon 字段直接写图标名（如 Setting、User）
for (const [name, comp] of Object.entries(Icons)) app.component(name, comp)
app.use(createPinia()).use(router).use(ElementPlus, { locale: zhCn }).directive('perm', vPerm).mount('#app')
