<template>
  <div class="app-shell">
    <header class="app-header">
      <RouterLink class="brand" to="/">Money Manager</RouterLink>
      <nav aria-label="Navegación principal">
        <RouterLink to="/">Inicio</RouterLink>
        <RouterLink to="/login">Ingresar</RouterLink>
      </nav>
    </header>

    <main>
      <RouterView />
    </main>
  </div>
</template>
