import { ref } from 'vue'
// Interface-only state. No tokens, request bodies or financial data are stored.
export const pendingWrites = ref(0)
