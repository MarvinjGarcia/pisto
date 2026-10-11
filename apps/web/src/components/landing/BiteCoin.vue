<script setup lang="ts">
import { useId } from 'vue'
import { isotype } from '../../assets/brand.generated'

// La moneda con una mordida: el gesto del logotipo («pisto» tiene una «o» mordida) llevado a
// ilustración. «A dónde se va tu pisto» — alguien le dio un mordisco. Se dibuja con los colores del
// tema (tinta sobre papel) y migajas sueltas junto al mordisco. Es decorativa.
const id = useId()
</script>

<template>
  <svg class="bite-coin" viewBox="0 0 226 200" aria-hidden="true" focusable="false">
    <defs>
      <mask :id="`${id}-bite`" maskUnits="userSpaceOnUse" x="0" y="0" width="226" height="200">
        <rect width="226" height="200" fill="#fff" />
        <circle cx="162" cy="48" r="32" fill="#000" />
      </mask>
    </defs>
    <g :mask="`url(#${id}-bite)`">
      <circle cx="100" cy="100" r="84" class="coin-face" />
      <circle cx="100" cy="100" r="84" class="coin-edge" />
      <circle cx="100" cy="100" r="66" class="coin-dots" />
    </g>
    <path class="coin-edge" d="M180.02 74.45 A32 32 0 0 1 139.10 25.65" />
    <svg x="62" y="62" width="76" height="76" :viewBox="isotype.viewBox" class="coin-mark">
      <path :d="isotype.d" fill="currentColor" fill-rule="evenodd" />
    </svg>
    <circle cx="196" cy="20" r="8" class="coin-crumb" />
    <circle cx="214" cy="46" r="5" class="coin-crumb" />
    <circle cx="190" cy="4" r="3.5" class="coin-crumb" />
  </svg>
</template>
