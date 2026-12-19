import { createTheme, type MantineColorsTuple } from '@mantine/core'

const night: MantineColorsTuple = [
  '#f0f0f4',
  '#c9c9d0',
  '#9a9aa2',
  '#6e6e76',
  '#48484d',
  '#38383d',
  '#2a2a2e',
  '#1a1a1d',
  '#0b0b0d',
  '#000000',
]

const brand: MantineColorsTuple = [
  '#eeeeff',
  '#d9d9ff',
  '#bdbeff',
  '#a5a6ff',
  '#8384f5',
  '#6566ec',
  '#4a4be2',
  '#3a3bc4',
  '#2e2f9f',
  '#22237a',
]

export const theme = createTheme({
  colors: { dark: night, brand },
  primaryColor: 'brand',
  primaryShade: { light: 6, dark: 6 },
  autoContrast: true,
  defaultRadius: 12,
  fontFamily: 'var(--sans)',
  fontFamilyMonospace: 'var(--mono)',
  headings: {
    fontFamily: 'var(--sans)',
    fontWeight: '700',
  },
  components: {
    ActionIcon: {
      defaultProps: { radius: 'xl' },
    },
    Button: {
      defaultProps: { radius: 'xl' },
    },
    Alert: {
      defaultProps: { radius: 12, variant: 'light' },
    },
    Card: {
      defaultProps: { radius: 12, bg: 'var(--raised)' },
    },
    Code: {
      defaultProps: { color: 'var(--void)' },
    },
    Input: {
      defaultProps: { variant: 'filled', radius: 12 },
    },
    Menu: {
      defaultProps: {
        radius: 16,
        shadow: 'xl',
        transitionProps: { transition: 'pop-top-right', duration: 140 },
      },
    },
    Modal: {
      defaultProps: {
        radius: 24,
        overlayProps: { backgroundOpacity: 0.6, blur: 6 },
        transitionProps: { transition: 'pop', duration: 180 },
      },
    },
    ModalRoot: {
      defaultProps: { radius: 24 },
    },
    Tooltip: {
      defaultProps: { radius: 'sm', openDelay: 250 },
    },
  },
})
