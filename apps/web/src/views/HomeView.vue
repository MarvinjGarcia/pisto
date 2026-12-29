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
import CardPattern from '../components/wallet/CardPattern.vue'

const auth = useAuthStore()
const extras = [
  ['Tres temas', 'Papel, Grafito y Bosque, en claro o en oscuro.'],
  [
    'Lo personal y lo del negocio',
    'Van en espacios aparte, cada uno con sus cuentas y categorías.',
  ],
  ['Respaldo', 'Descarga una copia de todo, o solo tus movimientos en un archivo para Excel.'],
  ['¿Vienes de Money Manager?', 'Sube tu respaldo y Pisto lo pasa a un espacio nuevo.'],
  ['Atajo de teclado', 'Con Ctrl + K anotas un gasto o cambias de pantalla.'],
  ['En el celular', 'Entras con la misma cuenta y ves los mismos datos.'],
]
</script>

<template>
  <div class="landing">
    <section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <h1 id="hero-title">
          ¿En qué se te va el <span class="hero-end">pisto?<BiteCoin /></span>
        </h1>
        <p class="hero-lead">
          Con Pisto anotas lo que gastas y lo que te entra, y ves cuánto tienes en cada cuenta y
          cuánto te queda del mes.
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
        <p class="hero-note muted">
          <span>Lempiras, dólares y euros.</span> <span>En la computadora y en el celular.</span>
        </p>
      </div>

      <HeroArt />
    </section>

    <section class="strip" aria-labelledby="strip-title">
      <h2 id="strip-title" class="strip-title">
        Ponle icono y color a tus categorías
        <span class="muted">
          Hay {{ categoryIconCatalog.length }} iconos y {{ categoryPalette.length }} colores para
          escoger.
        </span>
      </h2>
      <CategoryStrip />
    </section>

    <section class="feature is-green" aria-labelledby="feature-1">
      <CardPattern design="topo" />
      <div class="feature-copy">
        <h2 id="feature-1">Anota el gasto antes de guardar el vuelto</h2>
        <p>
          Pones el monto, tocas la categoría y guardas. La última cuenta que usaste ya sale marcada,
          y si te equivocas tocas Deshacer.
        </p>
        <ul class="ticks">
          <li>Las categorías que más usas salen de primero.</li>
          <li>Si se te juntaron varios gastos, los anotas todos juntos.</li>
          <li>Después los encuentras por nota, categoría, cuenta o fecha.</li>
        </ul>
      </div>
      <div class="feature-art"><MovementsShot /></div>
    </section>

    <section class="feature is-flip is-amber" aria-labelledby="feature-2">
      <div class="feature-copy">
        <h2 id="feature-2">Las compras con tarjeta llegan solas</h2>
        <p>
          Cuando pagas con tarjeta, el banco te manda un correo. Pisto recibe ese aviso, le sugiere
          una categoría y lo deja en Por confirmar hasta que lo revises.
        </p>
        <ul class="ticks">
          <li>Funciona con BAC, Promerica, Ficohsa, Atlántida y Kash.</li>
          <li>Si una compra se parece a otra que ya anotaste, te pregunta.</li>
          <li>Necesitas Gmail y pegar un script una sola vez. Pisto no entra a tu correo.</li>
        </ul>
      </div>
      <div class="feature-art"><NoticesShot /></div>
    </section>

    <section class="feature" aria-labelledby="feature-3">
      <div class="feature-copy">
        <h2 id="feature-3">Cuánto tienes y dónde lo tienes</h2>
        <p>
          Cada cuenta es una tarjeta con su color. Los dólares no se suman con los lempiras, y si
          hay una cuenta que no quieres contar, la dejas aparte.
        </p>
        <ul class="ticks">
          <li>
            Hay efectivo, banco, cooperativa y tarjeta de crédito, que te muestra lo que debes.
          </li>
          <li>Puedes esconder los saldos si alguien está viendo tu pantalla.</li>
        </ul>
      </div>
      <div class="feature-art"><AccountsShot /></div>
    </section>

    <section class="feature is-flip is-blue" aria-labelledby="feature-4">
      <CardPattern design="rings" />
      <div class="feature-copy">
        <h2 id="feature-4">Mira si vas gastando más que el mes pasado</h2>
        <p>
          La línea continua es este mes y la punteada, el anterior. Debajo salen las categorías
          donde más gastaste; al tocar una ves el detalle por nota.
        </p>
        <ul class="ticks">
          <li>También por semana, por año o entre dos fechas.</li>
          <li>Puedes verlo por categoría o por cuenta.</li>
        </ul>
      </div>
      <div class="feature-art"><StatsShot /></div>
    </section>

    <section class="extras" aria-labelledby="extras-title">
      <h2 id="extras-title" class="scribble">también trae</h2>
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
        <h2 id="closing-title">Anota el primer gasto hoy</h2>
        <p class="muted">Para crear la cuenta solo necesitas un correo y una contraseña.</p>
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
