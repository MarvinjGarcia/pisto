<script setup lang="ts">
import { RouterLink } from 'vue-router'
import { ArrowRight } from '@lucide/vue'
import { tagline } from '../lib/brand'
import { categoryIconCatalog } from '../lib/categoryIcons'
import { categoryPalette } from '../lib/categoryPalette'
import { useAuthStore } from '../stores/auth'
import PistoLogo from '../components/PistoLogo.vue'
import AccountsShot from '../components/landing/AccountsShot.vue'
import BiteCoin from '../components/landing/BiteCoin.vue'
import CategoryStrip from '../components/landing/CategoryStrip.vue'
import HeroArt from '../components/landing/HeroArt.vue'
import MovementsShot from '../components/landing/MovementsShot.vue'
import NoticesShot from '../components/landing/NoticesShot.vue'
import StatsShot from '../components/landing/StatsShot.vue'

const auth = useAuthStore()
const extras = [
  ['A tu gusto', 'Papel, Grafito o Bosque, en claro o en oscuro.'],
  [
    'Espacios separados',
    'Lo tuyo por un lado y lo del negocio por otro, cada uno con sus cuentas.',
  ],
  ['Tus datos son tuyos', 'Guarda un respaldo, o baja tus movimientos y ábrelos en Excel.'],
  ['Trae lo que ya tenías', 'Un respaldo de Pisto o de Money Manager entra a un espacio nuevo.'],
  ['Ctrl + K', 'Salta a cualquier pantalla o registra un gasto sin soltar el teclado.'],
  ['También en el celular', 'La misma cuenta en tu teléfono, para usarse con una mano.'],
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

      <HeroArt />
    </section>

    <section class="strip" aria-labelledby="strip-title">
      <h2 id="strip-title" class="strip-title">
        Tus categorías, con tu color y tu icono
        <span class="muted">
          {{ categoryIconCatalog.length }} iconos y {{ categoryPalette.length }} colores para que
          cada gasto se reconozca de lejos.
        </span>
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
          <li>¿Se te juntaron? Anota varios de una vez.</li>
          <li>Busca por nota, categoría o cuenta, sin importar tildes.</li>
        </ul>
      </div>
      <div class="feature-art"><MovementsShot /></div>
    </section>

    <section class="feature is-flip" aria-labelledby="feature-2">
      <div class="feature-copy">
        <p class="scribble kicker" aria-hidden="true">llega solo</p>
        <h2 id="feature-2">Lo que avisa tu banco, casi anotado.</h2>
        <p>
          Con un pequeño script en tu Gmail, los avisos de compra de tu banco caen en Por confirmar,
          con su categoría sugerida. Tú decides cuáles se guardan.
        </p>
        <ul class="ticks">
          <li>Lee avisos de BAC, Promerica, Ficohsa, Atlántida y Kash.</li>
          <li>Te dice si algo parece repetido antes de guardarlo.</li>
          <li>Pisto no entra a tu correo: solo recibe esos avisos.</li>
        </ul>
      </div>
      <div class="feature-art"><NoticesShot /></div>
    </section>

    <section class="feature" aria-labelledby="feature-3">
      <div class="feature-copy">
        <p class="scribble kicker" aria-hidden="true">cada cosa en su lugar</p>
        <h2 id="feature-3">Cada moneda, en su sitio.</h2>
        <p>
          Tus cuentas son tarjetas en una billetera. Lempiras, dólares y euros nunca se mezclan en
          un total, y tú dices qué cuentas suman y cuáles van aparte.
        </p>
        <ul class="ticks">
          <li>Efectivo, banco, cooperativa o tarjeta, con el color y el fondo que elijas.</li>
          <li>Tu tarjeta de crédito dice cuánto debes.</li>
          <li>Oculta los saldos con un toque cuando alguien mira.</li>
        </ul>
      </div>
      <div class="feature-art"><AccountsShot /></div>
    </section>

    <section class="feature is-flip" aria-labelledby="feature-4">
      <div class="feature-copy">
        <p class="scribble kicker" aria-hidden="true">sin sustos a fin de mes</p>
        <h2 id="feature-4">Tu mes, de un vistazo.</h2>
        <p>
          Mira cómo vas contra el mes pasado, día a día, y en qué se fue. Toca una categoría para
          ver el detalle, nota por nota.
        </p>
        <ul class="ticks">
          <li>Por semana, mes o año, o entre las fechas que quieras.</li>
          <li>Repartido por categoría o por cuenta.</li>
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
