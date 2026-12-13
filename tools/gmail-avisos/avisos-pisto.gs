/**
 * Avisos de los bancos → Pisto «Por confirmar».
 *
 * Corre dentro de tu propia cuenta de Google. Cada 10 minutos busca SOLO los
 * correos de los remitentes de abajo y los manda a la API de Pisto con tu
 * llave de avisos. Pisto nunca entra a tu correo.
 *
 * Instrucciones: tools/gmail-avisos/LEEME.md
 */

// Los mismos remitentes que entiende la API (apps/api/src/inbox/bank-notices.ts).
var REMITENTES = [
  'notificacion_hn@baccredomatic.com',
  'alertascompras@infobancopromerica.com',
  'notificaciones@bancopromerica.com',
  'notificaciones_ficohsa@ficohsa2.hn',
  'interbanca@ficohsa.com',
  'noreply@bancatlan.hn',
  'no-contestar@bancatlan.hn',
  'no-reply@kashlatam.com',
];

var URL_POR_DEFECTO = 'https://pisto-api.onrender.com/api/v1/inbox/notices';
// La primera vez se mandan los avisos de estos últimos días.
var DIAS_INICIALES = 7;
var MAXIMO_POR_VUELTA = 40;
// Render gratis duerme el servidor: se le da hasta ~3 minutos para despertar.
var INTENTOS = 4;
var ESPERA_ENTRE_INTENTOS_MS = 30 * 1000;
// Google corta cada ejecución a los 6 minutos: no se empieza otro intento
// pasados estos.
var TIEMPO_MAXIMO_MS = 4 * 60 * 1000;

/** Ejecuta esto UNA vez: deja la revisión programada cada 10 minutos. */
function instalar() {
  leerLlave_();
  ScriptApp.getProjectTriggers().forEach(function (trigger) {
    if (trigger.getHandlerFunction() === 'revisarAvisos') ScriptApp.deleteTrigger(trigger);
  });
  ScriptApp.newTrigger('revisarAvisos').timeBased().everyMinutes(10).create();
  revisarAvisos();
  Logger.log('Listo: Pisto revisará tus avisos cada 10 minutos.');
}

/** Detiene la revisión automática. */
function desinstalar() {
  ScriptApp.getProjectTriggers().forEach(function (trigger) {
    ScriptApp.deleteTrigger(trigger);
  });
  Logger.log('Revisión automática detenida.');
}

function revisarAvisos() {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return;
  try {
    revisar_();
  } finally {
    lock.releaseLock();
  }
}

function revisar_() {
  var propiedades = PropertiesService.getScriptProperties();
  var llave = leerLlave_();
  var url = propiedades.getProperty('PISTO_URL') || URL_POR_DEFECTO;
  var desde = Number(propiedades.getProperty('ULTIMO_ENVIADO')) ||
    Date.now() - DIAS_INICIALES * 24 * 3600 * 1000;

  // Una hora de margen por correos que Gmail indexa tarde; Pisto ignora repetidos.
  var consulta = 'from:(' + REMITENTES.join(' OR ') + ') after:' +
    Math.floor((desde - 3600 * 1000) / 1000);
  var mensajes = [];
  GmailApp.search(consulta, 0, 100).forEach(function (hilo) {
    hilo.getMessages().forEach(function (mensaje) {
      var remitente = direccion_(mensaje.getFrom());
      if (REMITENTES.indexOf(remitente) >= 0 && mensaje.getDate().getTime() >= desde) {
        mensajes.push(mensaje);
      }
    });
  });
  mensajes.sort(function (a, b) { return a.getDate() - b.getDate(); });

  var inicio = Date.now();
  var enviados = 0;
  for (var i = 0; i < mensajes.length && enviados < MAXIMO_POR_VUELTA; i++) {
    var mensaje = mensajes[i];
    var codigo = enviar_(url, llave, {
      from: mensaje.getFrom(),
      subject: mensaje.getSubject(),
      receivedAt: mensaje.getDate().toISOString(),
      text: mensaje.getPlainBody().slice(0, 200000),
    }, inicio);
    if (codigo === 401) {
      throw new Error('Pisto no aceptó la llave de avisos. Genera una nueva en la app.');
    }
    if (codigo === 0) {
      // Pisto no despertó a tiempo: se sigue desde este aviso en la próxima vuelta.
      Logger.log('Pisto no respondió; se reintenta en 10 minutos.');
      break;
    }
    if (codigo >= 400) {
      // La API rechazó este correo (formato raro): se salta para no trabar los demás.
      Logger.log('Pisto rechazó un aviso (' + codigo + '): ' + mensaje.getSubject());
    } else {
      enviados++;
    }
    // +1 ms: el último enviado no se vuelve a mandar en la próxima vuelta.
    propiedades.setProperty('ULTIMO_ENVIADO', String(mensaje.getDate().getTime() + 1));
  }
  if (!mensajes.length) {
    propiedades.setProperty('ULTIMO_ENVIADO', String(Math.max(desde, Date.now() - 3600 * 1000)));
  }
  Logger.log(enviados + ' avisos enviados a Pisto.');
}

/**
 * Manda un aviso y devuelve el código HTTP. Si el servidor está despertando
 * (sin respuesta, 429 o 5xx) espera y reintenta; devuelve 0 si no despertó.
 */
function enviar_(url, llave, cuerpo, inicio) {
  for (var intento = 1; intento <= INTENTOS; intento++) {
    try {
      var codigo = UrlFetchApp.fetch(url, {
        method: 'post',
        contentType: 'application/json',
        headers: { Authorization: 'Bearer ' + llave },
        muteHttpExceptions: true,
        payload: JSON.stringify(cuerpo),
      }).getResponseCode();
      if (codigo !== 429 && codigo < 500) return codigo;
      Logger.log('Pisto respondió ' + codigo + ' (intento ' + intento + ').');
    } catch (error) {
      Logger.log('Pisto no respondió (intento ' + intento + '): ' + error.message);
    }
    if (intento === INTENTOS || Date.now() - inicio > TIEMPO_MAXIMO_MS) break;
    Utilities.sleep(ESPERA_ENTRE_INTENTOS_MS);
  }
  return 0;
}

function leerLlave_() {
  var llave = PropertiesService.getScriptProperties().getProperty('PISTO_KEY');
  if (!llave || llave.indexOf('pisto_nk_') !== 0) {
    throw new Error('Falta la propiedad PISTO_KEY con tu llave de avisos de Pisto.');
  }
  return llave.trim();
}

function direccion_(desde) {
  var coincide = /<([^>]+)>/.exec(desde);
  return (coincide ? coincide[1] : desde).trim().toLowerCase();
}
