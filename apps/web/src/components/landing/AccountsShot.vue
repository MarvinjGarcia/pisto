<script setup lang="ts">
import AccountDot from '../AccountDot.vue'

// «Cuentas» con datos de ejemplo: cada moneda suma por separado y una cuenta puede quedar fuera
// del total.
const accounts = [
  { name: 'Efectivo', kind: 'cash', sub: 'Efectivo · HNL', amount: 'L 11,996.00' },
  { name: 'Cuenta de banco', kind: 'bank', sub: 'Cuenta bancaria · HNL', amount: 'L 135,253.00' },
  {
    name: 'Tarjeta de crédito',
    kind: 'credit',
    sub: 'Tarjeta de crédito · HNL',
    amount: '−L 4,152.00',
    negative: true,
  },
  { name: 'Ahorros en dólares', kind: 'bank', sub: 'Cuenta bancaria · USD', amount: '$1,200.00' },
  { name: 'Caja chica', kind: 'cash', sub: 'Efectivo · HNL · Fuera del total', amount: 'L 900.00' },
]
</script>

<template>
  <figure class="shot" aria-hidden="true" inert>
    <section class="account-totals">
      <div class="totals-head"><span class="muted">Total</span></div>
      <p class="total-line tabular"><strong>L 143,097.00</strong><span class="muted">HNL</span></p>
      <p class="total-line tabular"><strong>$1,200.00</strong><span class="muted">USD</span></p>
      <p class="muted small">Suma de las cuentas activas incluidas en el total.</p>
    </section>
    <ul class="account-list">
      <li v-for="account in accounts" :key="account.name" class="account-row">
        <div class="account-main">
          <AccountDot :kind="account.kind" />
          <span class="movement-text">
            <span class="movement-title">{{ account.name }}</span>
            <span class="movement-sub">{{ account.sub }}</span>
          </span>
          <span class="movement-amount tabular" :class="{ 'is-negative': account.negative }">{{
            account.amount
          }}</span>
        </div>
      </li>
    </ul>
  </figure>
</template>
