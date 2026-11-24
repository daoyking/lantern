// 三主题系统：dark（默认）/ light / purple
// localStorage key: notchisle-theme
const STORAGE_KEY = 'notchisle-theme'
const THEMES = ['dark', 'light', 'purple']

function applyTheme(theme) {
  if (!THEMES.includes(theme)) theme = 'dark'
  const root = document.documentElement
  root.setAttribute('data-theme', theme)
  try {
    localStorage.setItem(STORAGE_KEY, theme)
  } catch {
    /* 隐私模式下静默降级 */
  }
  document.querySelectorAll('[data-theme-choice]').forEach((btn) => {
    btn.setAttribute('aria-pressed', String(btn.dataset.themeChoice === theme))
  })
}

export function initTheme() {
  let saved = 'dark'
  try {
    saved = localStorage.getItem(STORAGE_KEY) || 'dark'
  } catch {
    /* ignore */
  }
  applyTheme(saved)

  document.querySelectorAll('[data-theme-choice]').forEach((btn) => {
    btn.addEventListener('click', () => applyTheme(btn.dataset.themeChoice))
  })
}

export { applyTheme }
