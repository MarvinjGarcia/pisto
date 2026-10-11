<script setup lang="ts">
import { RouterLink } from 'vue-router'
import { ArrowRight } from '@lucide/vue'
import { tagline } from '../lib/brand'
import { useAuthStore } from '../stores/auth'
import PistoLogo from '../components/PistoLogo.vue'
import AccountsShot from '../components/landing/AccountsShot.vue'
import BiteCoin from '../components/landing/BiteCoin.vue'
import CategoryStrip from '../components/landing/CategoryStrip.vue'
import MovementsShot from '../components/landing/MovementsShot.vue'
import PhoneMock from '../components/landing/PhoneMock.vue'
import ProductMock from '../components/landing/ProductMock.vue'
import StatsShot from '../components/landing/StatsShot.vue'

const auth = useAuthStore()
const extras = [
  ['Claro u oscuro', 'Sigue al sistema o elige el tuyo con un toque.'],
  ['Ctrl + K', 'Salta a cualquier pantalla o registra un gasto sin soltar el teclado.'],
  ['Importa tu respaldo', 'Trae tus datos de la app anterior a un espacio nuevo, sin mezclarlos.'],
  ['También en el celular', 'La misma pantalla, pensada para usarse con una mano.'],
]
</script>

<template>
  <div class="landing">
    <section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <h1 id="hero-title">Sabe a dónde se va tu pisto.</h1>
        <p class="hero-lead">
          Pisto es tu gestor de gastos personal: anota cada movimiento en segundos, ten a la vista
          tus saldos por cuenta y entiende tu mes de un vistazo.
        </p>
        <div class="hero-actions">
          <RouterLink v-if="auth.signedIn" class="btn btn-primary btn-large" to="/dashboard">
            Abrir Pisto <ArrowRight :size="18" aria-hidden="true" />
          </RouterLink>
          <template v-else>
            <RouterLink class="btn btn-primary btn-large" to="/login?modo=registro">
              Crear mi cuenta <ArrowRight :size="18" aria-hidden="true" />
            </RouterLink>
            <RouterLink class="btn btn-outline btn-large" to="/login">Ya tengo cuenta</RouterLink>
          </template>
        </div>
        <p class="hero-note muted">Lempiras, dólares o euros · en tu navegador y en el celular</p>
      </div>

      <div class="hero-art">
        <BiteCoin class="hero-coin" />
        <ProductMock />
        <PhoneMock />
        <p class="scribble hero-scribble" aria-hidden="true">
          <span>cuatro toques y listo</span>
          <svg viewBox="0 0 110 70" width="110" height="70" focusable="false">
            <path d="M6 8 C 38 2, 82 20, 94 54" />
            <path d="M80 44 L 95 58 L 100 38" />
          </svg>
        </p>
      </div>
    </section>

    <section class="strip" aria-labelledby="strip-title">
      <h2 id="strip-title" class="strip-title">
        Tus categorías, con tu color y tu icono
        <span class="muted">69 iconos y 16 colores para que cada gasto se reconozca de lejos.</span>
      </h2>
      <CategoryStrip />
    </section>

    <section class="feature" aria-labelledby="feature-1">
      <div class="feature-copy">
        <p class="scribble kicker" aria-hidden="true">sin vueltas</p>
        <h2 id="feature-1">Anotar es cuestión de segundos.</h2>
        <p>
          Escribes el monto, eliges la categoría y listo: la cuenta de siempre ya viene marcada. Si
          te equivocas, anulas y deshaces con un toque; nada se borra de verdad.
        </p>
        <ul class="ticks">
          <li>Las categorías que más usas salen primero.</li>
          <li>Busca por nota, categoría o cuenta, sin importar tildes.</li>
          <li>Anular no borra: el movimiento se puede restaurar.</li>
        </ul>
      </div>
      <div class="feature-art"><MovementsShot /></div>
    </section>

    <section class="feature is-flip" aria-labelledby="feature-2">
      <div class="feature-copy">
        <p class="scribble kicker" aria-hidden="true">cada cosa en su lugar</p>
        <h2 id="feature-2">Cada moneda, en su sitio.</h2>
        <p>
          Lempiras, dólares y euros viven en cuentas separadas y nunca se mezclan en un total. Marca
          qué cuentas cuentan y cuáles no, y archiva las que ya no uses sin perder su historial.
        </p>
        <ul class="ticks">
          <li>Efectivo, banco o tarjeta, cada uno con su icono.</li>
          <li>Saldo inicial, también si es una deuda.</li>
          <li>Oculta los saldos con un toque cuando alguien mira.</li>
        </ul>
      </div>
      <div class="feature-art"><AccountsShot /></div>
    </section>

    <section class="feature" aria-labelledby="feature-3">
      <div class="feature-copy">
        <p class="scribble kicker" aria-hidden="true">sin sustos a fin de mes</p>
        <h2 id="feature-3">Tu mes, de un vistazo.</h2>
        <p>
          Compara lo que gastaste con el período anterior, mira en qué categorías se fue y toca una
          para ver sus movimientos.
        </p>
        <ul class="ticks">
          <li>Los últimos 7 o 30 días, este mes o el rango que quieras.</li>
          <li>Las gráficas se pueden leer como tabla, sin depender del color.</li>
          <li>Cifras exactas, sin redondeos raros.</li>
        </ul>
      </div>
      <div class="feature-art"><StatsShot /></div>
    </section>

    <section class="extras" aria-labelledby="extras-title">
      <h2 id="extras-title" class="scribble">y además…</h2>
      <dl>
        <div v-for="[term, detail] in extras" :key="term">
          <dt>{{ term }}</dt>
          <dd>{{ detail }}</dd>
        </div>
      </dl>
    </section>

    <section v-if="!auth.signedIn" class="closing" aria-labelledby="closing-title">
      <BiteCoin class="closing-coin" />
      <div>
        <h2 id="closing-title">Empieza con tu primer movimiento.</h2>
        <p class="muted">Crea tu cuenta en un minuto y deja de preguntarte a dónde se fue.</p>
      </div>
      <RouterLink class="btn btn-primary btn-large" to="/login?modo=registro">
        Crear mi cuenta
      </RouterLink>
    </section>

    <footer class="landing-foot">
      <PistoLogo />
      <p class="muted">{{ tagline }}</p>
      <nav aria-label="Pie de página">
        <RouterLink v-if="auth.signedIn" to="/dashboard">Abrir Pisto</RouterLink>
        <template v-else>
          <RouterLink to="/login">Ingresar</RouterLink>
          <RouterLink to="/login?modo=registro">Crear cuenta</RouterLink>
        </template>
      </nav>
    </footer>
  </div>
</template>
