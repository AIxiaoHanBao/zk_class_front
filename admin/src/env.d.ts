export {}

declare module 'vue' {
  interface ComponentCustomProperties {
    $perm: (perm: string | string[]) => boolean
  }
}
