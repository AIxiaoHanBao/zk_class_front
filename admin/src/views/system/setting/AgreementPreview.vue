<script setup lang="ts">
import { computed } from 'vue'

// 协议预览：只支持标题、列表、加粗、段落（先转义，再套标签，不会执行内容里的 HTML）
const props = defineProps<{ source: string }>()

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')
const inline = (s: string) => esc(s).replace(/\*\*(.+?)\*\*/g, '<b>$1</b>')

const html = computed(() => {
  const out: string[] = []
  let list: 'ol' | 'ul' | null = null
  const close = () => {
    if (list) out.push(`</${list}>`)
    list = null
  }
  for (const raw of props.source.split('\n')) {
    const line = raw.trim()
    let m
    if (!line) {
      close()
    } else if ((m = line.match(/^(#{1,4})\s+(.*)$/))) {
      close()
      const n = Math.min(m[1].length + 2, 6)
      out.push(`<h${n}>${inline(m[2])}</h${n}>`)
    } else if ((m = line.match(/^(\d+\.|[-*])\s+(.*)$/))) {
      const kind = m[1].endsWith('.') ? 'ol' : 'ul'
      if (list !== kind) {
        close()
        out.push(`<${kind}>`)
        list = kind
      }
      out.push(`<li>${inline(m[2])}</li>`)
    } else {
      close()
      out.push(`<p>${inline(line)}</p>`)
    }
  }
  close()
  return out.join('')
})
</script>

<template>
  <!-- eslint-disable-next-line vue/no-v-html -- 已转义 -->
  <div class="md" v-html="html" />
</template>

<style scoped>
.md {
  font-size: 14px;
  line-height: 1.7;
}
.md :deep(h4) {
  margin: 16px 0 6px;
}
.md :deep(p),
.md :deep(ol),
.md :deep(ul) {
  margin: 6px 0;
}
</style>
