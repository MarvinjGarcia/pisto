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

  var enviados = 0;
  for (var i = 0; i < mensajes.length && enviados < MAXIMO_POR_VUELTA; i++) {
    var mensaje = mensajes[i];
    var respuesta = UrlFetchApp.fetch(url, {
      method: 'post',
      contentType: 'application/json',
      headers: { Authorization: 'Bearer ' + llave },
      muteHttpExceptions: true,
      payload: JSON.stringify({
        from: mensaje.getFrom(),
        subject: mensaje.getSubject(),
        receivedAt: mensaje.getDate().toISOString(),
        text: mensaje.getPlainBody().slice(0, 200000),
      }),
    });
    var codigo = respuesta.getResponseCode();
    if (codigo === 401) {
      throw new Error('Pisto no aceptó la llave de avisos. Genera una nueva en la app.');
    }
    if (codigo < 200 || codigo >= 300) {
      // Pisto puede estar despertando: se reintenta en la siguiente vuelta.
      Logger.log('Pisto respondió ' + codigo + '; se reintenta en 10 minutos.');
      break;
    }
    // +1 ms: el último enviado no se vuelve a mandar en la próxima vuelta.
    propiedades.setProperty('ULTIMO_ENVIADO', String(mensaje.getDate().getTime() + 1));
    enviados++;
  }
  if (!mensajes.length) {
    propiedades.setProperty('ULTIMO_ENVIADO', String(Math.max(desde, Date.now() - 3600 * 1000)));
  }
  Logger.log(enviados + ' avisos enviados a Pisto.');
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
