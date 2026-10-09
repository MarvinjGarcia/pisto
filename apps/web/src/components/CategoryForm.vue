<script setup lang="ts">
import { ref } from 'vue'
import { Save, X } from '@lucide/vue'
import {
  categoryIcons,
  type Category,
  type CategoryChanges,
  type CategoryIconName,
  type CategoryKind,
} from '../lib/categories'
import CategoryIcon from './CategoryIcon.vue'

const props = defineProps<{ category: Category | null; busy: boolean }>()
const emit = defineEmits<{ save: [data: CategoryChanges & { kind: CategoryKind }]; cancel: [] }>()
const name = ref(props.category?.name ?? '')
const kind = ref<CategoryKind>(props.category?.kind ?? 'expense')
const color = ref(
  props.category?.color && /^#[0-9a-f]{6}$/i.test(props.category.color)
    ? props.category.color
    : '#18864b',
)
const icon = ref<CategoryIconName>(
  props.category?.icon && Object.keys(categoryIcons).includes(props.category.icon)
    ? (props.category.icon as CategoryIconName)
    : 'tag',
)
const error = ref('')
function submit() {
  if (props.busy) return
  error.value = ''
  if (!name.value.trim()) {
    error.value = 'Escribe un nombre para la categoría.'
    return
  }
  emit('save', { name: name.value.trim(), kind: kind.value, color: color.value, icon: icon.value })
}
</script>
<template>
  <form class="account-form category-form" @submit.prevent="submit">
    <h3>{{ category ? 'Editar categoría' : 'Nueva categoría' }}</h3>
    <label
      >Nombre<input
        v-model="name"
        name="categoryName"
        required
        maxlength="100"
        autocomplete="off"
        :disabled="busy"
        placeholder="Ej. Alimentación o Salario"
    /></label>
    <label v-if="!category"
      >Tipo<select v-model="kind" name="categoryKind" :disabled="busy">
        <option value="expense">Gasto</option>
        <option value="income">Ingreso</option>
      </select></label
    >
    <p v-else class="form-hint">
      Tipo: {{ category.kind === 'expense' ? 'Gasto' : 'Ingreso' }}. No se cambia para proteger el
      historial.
    </p>
    <label>Color<input v-model="color" name="categoryColor" type="color" :disabled="busy" /></label>
    <fieldset :disabled="busy" class="icon-picker-fieldset">
      <legend>Icono</legend>
      <div class="icon-picker">
        <button
          v-for="(label, value) in categoryIcons"
          :key="value"
          type="button"
          class="secondary-button"
          :aria-label="`Icono ${label}`"
          :aria-pressed="icon === value"
          @click="icon = value"
        >
          <CategoryIcon :icon="value" :color="color" /><span>{{ label }}</span>
        </button>
      </div>
    </fieldset>
    <div class="category-preview">
      <CategoryIcon :icon="icon" :color="color" /><span>{{ name || 'Vista previa' }}</span>
    </div>
    <p v-if="error" class="form-error" role="alert">{{ error }}</p>
    <div class="form-actions">
      <button type="submit" :disabled="busy">
        <Save :size="18" aria-hidden="true" />{{
          busy ? 'Guardando…' : 'Guardar categoría'
        }}</button
      ><button type="button" class="secondary-button" :disabled="busy" @click="emit('cancel')">
        <X :size="18" aria-hidden="true" />Cancelar
      </button>
    </div>
  </form>
</template>
