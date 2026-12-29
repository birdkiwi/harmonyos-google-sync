<p align="center">
  <img src="docs/logo.png" width="160" alt="Logotipo de Synchronizer: un cocodrilo con flechas de sincronización">
</p>

# Synchronizer

[English](README.md) · [Русский](README.ru.md) · [简体中文](README.zh-CN.md) · **Español**

Sincroniza Google Contactos y Google Calendar con los contactos y el calendario de HarmonyOS (API 26).

<p align="center">
  <img src="docs/screenshots/contacts.png" width="240" alt="Pestaña Contactos">
  <img src="docs/screenshots/calendar.png" width="240" alt="Pestaña Calendario">
  <img src="docs/screenshots/settings.png" width="240" alt="Pestaña Ajustes">
</p>

## Configuración

### 1. Google Cloud

1. Crea un proyecto en https://console.cloud.google.com y activa **People API** y **Google Calendar API**.
2. Configura la pantalla de consentimiento de OAuth: tipo de usuario *External*, permisos `openid`, `email`,
   `https://www.googleapis.com/auth/contacts` y `https://www.googleapis.com/auth/calendar`. Añade tu cuenta como
   usuario de prueba.
3. Crea un ID de cliente de OAuth de tipo **iOS** con el nombre de paquete (bundle name) de la app como bundle ID.
   Google no tiene un tipo para HarmonyOS; el de iOS permite volver mediante un esquema propio y no necesita secreto
   de cliente.
4. Sustituye `YOUR_CLIENT_ID` por la parte anterior a `.apps.googleusercontent.com` en **ambos** archivos:
   - `products/default/src/main/ets/config/GoogleConfig.ets`
   - `products/default/src/main/module.json5` (el esquema de retorno)

Mientras la pantalla de consentimiento esté en *Testing*, Google caduca el inicio de sesión a los 7 días.

#### Tu propio cliente, sin recompilar

También se puede usar un cliente de Google propio desde la app instalada: **Ajustes → Configuración avanzada**. Para
ello se crea en el propio proyecto un ID de cliente de tipo **Desktop app** (no iOS), se activan las API como en los
pasos 1–2 y se introducen el ID de cliente (con o sin `.apps.googleusercontent.com`) y el secreto de cliente. El
cliente solo se puede cambiar con la sesión cerrada, porque Google vincula el inicio de sesión al cliente que lo
emitió. Las instrucciones paso a paso para los usuarios están en la app: **Configuración avanzada → Cómo obtener el
ID y el secreto del cliente** (`pages/ClientHelp.ets`, textos `client_help_*` en `scripts/strings.py`).

Un cliente iOS solo puede devolver el navegador a `com.googleusercontent.apps.<prefix>`. La app solo recibe el único
esquema de `module.json5`, así que otro cliente no podría volver a ella. Un cliente Desktop app vuelve en cambio a
`http://127.0.0.1:<port>`: durante el inicio de sesión la app escucha en un puerto local libre
(`google/Loopback.ets`), pide al sistema que retrase su suspensión y luego muestra una página con un botón que vuelve
a abrir la app.

### 2. Firma de Huawei

`READ_CONTACTS` y `WRITE_CONTACTS` son permisos restringidos (`system_basic`). Los permisos del calendario
(`READ_CALENDAR`, `WRITE_CALENDAR`) son normales y no necesitan aprobación. Elige tu nombre de paquete en
`AppScope/app.json5`, solicita ambos permisos en AppGallery Connect y firma con un perfil que los incluya. Sin eso la
app no se instala.

El `build-profile.json5` del repositorio no tiene configuración de firma. En DevEco Studio abre **File → Project
Structure → Signing Configs** e inicia sesión (o elige tu propio certificado y perfil); DevEco añade la configuración
localmente.

## Cómo funciona la sincronización

Ajustes tiene una dirección para los contactos y otra para los calendarios: en ambos sentidos, solo Google → este
dispositivo, solo este dispositivo → Google, o desactivado.

- En ambos sentidos: los cambios en campos distintos se combinan. Si ambos lados cambiaron el mismo valor, gana Google.
  Un registro eliminado en un lado se elimina en el otro, salvo que se haya editado allí; en ese caso se restaura.
- En un sentido: solo se copian los cambios del lado de origen, y siempre ganan. Los registros eliminados en el
  destino siguen eliminados; los que solo existen en el destino no se tocan.
- La primera sincronización, y cada sincronización que elimina algo, muestran un resumen y esperan confirmación.
- La sincronización se ejecuta al pulsar el botón, con la app abierta. No hay sincronización en segundo plano.

### Contactos
- Se sincronizan: nombre, apodo, nota, empresa, cargo, cumpleaños, teléfonos, correos, direcciones, sitios web.
- No se sincronizan y se dejan como están: fotos, grupos/etiquetas, cumpleaños sin año, otras fechas, mensajería
  instantánea, relaciones.

### Calendarios
- Cada calendario de Google elegido tiene su propio calendario en el teléfono, llamado "<nombre> (Google)". Solo se
  sincronizan los eventos de esos calendarios; los demás calendarios del teléfono no se tocan.
- Se sincronizan: título, hora, zona horaria, todo el día, ubicación, descripción, recordatorios, reglas de
  repetición y fechas omitidas. Los invitados y el enlace de la reunión solo se copian al teléfono. Nunca se envían
  correos de invitación.
- Los eventos que terminaron hace más de 90 días no se tocan.
- Se copian al teléfono pero nunca se cambian en Google: los eventos de calendarios que no puedes editar, los
  organizados por otra persona, los eventos especiales (fuera de la oficina, cumpleaños, ...) y los eventos
  periódicos cuya regla el teléfono no puede representar, como "el último viernes del mes". Esos se copian como
  eventos sueltos para el próximo año.
- Una repetición modificada de un evento periódico es un evento aparte en el teléfono.

## Código (`products/default/src/main/ets`)

| Ruta | Función |
| --- | --- |
| `model/`, `sync/Merge.ets`, `sync/Planner.ets` | Emparejamiento, combinación y modos de sincronización; sin API del sistema |
| `calendar/` | Conversión de eventos, reglas de repetición, zonas horarias |
| `sync/ContactSync.ets`, `sync/CalendarSync.ets` | Leen ambos lados y aplican el plan |
| `google/` | Inicio de sesión, People API, Calendar API |
| `device/` | Permisos, contactos y calendarios del teléfono |
| `store/` | Base de datos cifrada con emparejamientos y ajustes |
| `view/`, `pages/` | Pestañas: Contactos, Calendario, Ajustes |

Las pruebas unitarias están en `products/default/src/test`. `hvigorw test` necesita el previsualizador de DevEco;
para ejecutarlas en Node normal: `node scripts/run-unit-tests.cjs`.

## Idiomas

La app está en inglés, ruso, chino simplificado y español, y sigue el idioma del dispositivo (inglés para cualquier
otro). Todos los textos están en una sola tabla en `scripts/strings.py`. Para cambiar o añadir un texto, edita la
tabla y ejecuta `python3 scripts/strings.py`: escribe todos los `resources/<language>/element/string.json` y
comprueba que cada idioma tenga todos los textos y los mismos marcadores `%s` y `%d`. No edites esos archivos JSON a
mano.

## Licencia

[MIT](LICENSE)
