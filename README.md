# Investigación de accesos SSH fallidos

## Estado

Investigación y regla verificadas con datos sintéticos y con registros reales de una VM Ubuntu. El 10 de diciembre de 2026 se reprodujeron tanto un caso sin alerta como un caso positivo.

## Caso y pregunta

El equipo de seguridad recibe una alerta por varios intentos fallidos de SSH en `srv-portfolio-01`. ¿Qué cuenta está afectada, desde qué origen y hubo un acceso correcto después? ¿Qué se puede concluir y qué falta para atribuirlo a una persona?

## Alcance y procedencia

`data/ssh_events.csv` fue creado para este laboratorio el 26 de noviembre de 2026. Son eventos **sintéticos**, inspirados en los campos habituales de registros SSH, no una exportación literal de `auth.log` ni evidencia de un incidente real. Las direcciones IP son de ejemplo. Todos los tiempos están en UTC. No hay contraseñas ni datos personales.

## Herramientas

- PowerShell 7 (`pwsh`) en Windows para importar el CSV, investigar y probar la regla. El ejercicio se reproduce con esta herramienta y los archivos del repositorio.
- Ubuntu Server, OpenSSH y `journalctl` para la [validación en una VM](docs/validacion-ubuntu.md).

## Reproducir

Abre PowerShell 7, sitúate en la carpeta del proyecto y ejecuta estos comandos.

```powershell
$PSVersionTable.PSVersion
./queries/investigate.ps1
./detection/detect.ps1 | Format-List
./tests/verify.ps1
```

La consulta imprime la línea temporal, un resumen y el recuento de fallos anteriores a cada éxito. La detección devuelve objetos que se pueden exportar con `Export-Csv`. La prueba comprueba los resultados contra los valores esperados y termina con error si difieren. [Guía paso a paso](docs/clase-practica.md).

## Fase 1: preparación y comprobación

Desde esta carpeta en PowerShell:

```powershell
$rows = Import-Csv .\data\ssh_events.csv
$rows.Count
$rows | Group-Object event | Select-Object Name,Count
Get-FileHash .\data\ssh_events.csv -Algorithm SHA256
```

Resultado esperado para el archivo suministrado: 11 eventos; `failed` = 8, `success` = 2 y `session_closed` = 1. Guardar el hash calculado en la sección siguiente.

### Resultado confirmado por Codex

11 eventos: 8 `failed`, 2 `success`, 1 `session_closed`. SHA-256 del CSV: `CF1CF4F624B037464DC4736E012568D6C9044C9DA563D552D6894F065495E7A6`.

### Resultado confirmado por el estudiante

Pendiente de ejecutar. Anotar fecha, versión de PowerShell, conteos y SHA-256.

## Línea temporal y hallazgos

Ejecutar `./queries/investigate.ps1`. Consulta y salida reproducible en `queries/investigate.ps1` y `evidence/investigation-output.txt`.

- `deploy` desde `192.0.2.44`: seis fallos entre 09:00:00 y 09:01:30 UTC; acceso correcto a las 09:02:04 UTC, sesión `S-104`; cierre a las 09:02:20 UTC.
- `ana` desde `198.51.100.18`: dos fallos a las 10:15:00 y 10:15:32 UTC; acceso correcto a las 10:16:10 UTC, sesión `S-105`.

La misma cuenta e IP relacionan los eventos dentro de este conjunto de datos. No permiten atribuir el acceso a una persona: podrían intervenir NAT, proxy, equipo compartido o una cuenta compartida. Tampoco hay comandos ejecutados ni registro de cambios durante `S-104`.

## Detección y pruebas

Ejecutar `./detection/detect.ps1`. La regla emite alerta si, para el mismo host, cuenta e IP, hay al menos cinco fallos en los cinco minutos anteriores a un acceso correcto.

- Caso positivo: `deploy`, seis fallos y éxito, **una alerta** ([salida](evidence/detection-positive.txt)).
- Error habitual: `ana`, dos fallos y éxito, **cero alertas** ([salida](evidence/detection-benign.txt)).
- La [prueba de regresión](evidence/verification-output.txt) incluye el límite exacto de cinco minutos, el aislamiento entre servidores, cuentas e IP y el rechazo de fechas inválidas.

Son pruebas sobre datos sintéticos, no mediciones de precisión en producción. Para falsos positivos, revisar el contexto y después ajustar `-Threshold` o `-WindowMinutes`, documentando qué casos se perderían. Un origen compartido y automatizaciones legítimas pueden requerir una excepción justificada y acotada.

## Validación con registros reales de Ubuntu

Se usó `Lab-SSH-Ubuntu`, una VM dedicada con Ubuntu 24.04.5 LTS, red NAT y acceso desde Windows por `127.0.0.1:2222`. Se comprobó la versión con `cat /etc/os-release` por SSH. La cuenta `labuser` se autenticó por clave y leyó el diario mediante el grupo `adm`.

En Ubuntu se ejecutó:

```bash
journalctl -u ssh.service --since "10 minutes ago" --utc --no-pager -o short-iso
```

La captura original tuvo **15 líneas**, cuatro de ellas `Accepted publickey` para `labuser`, con origen `10.0.2.2`, la dirección que vio Ubuntu a través del NAT de VirtualBox. Los cuatro accesos quedaron registrados entre **23:46:35 y 23:47:12 UTC del 9 de diciembre de 2026** (00:46:35–00:47:12 del día 10 en Madrid). SHA-256 de la captura original guardada en `evidence/private/`: `2500E1A38FC0A72BE7F8EE8CA97B35C1EBC87EECCC3C2D74952ED3C8E6C31566`.

La [copia minimizada](evidence/ubuntu-ssh-journal-minimized.txt) conserva las cuatro entradas de autenticación sin el puerto efímero, el PID ni la huella de la clave. En el [CSV normalizado](evidence/ubuntu-ssh-normalized.csv), la hora se convirtió al formato UTC con `Z`, `Accepted publickey` se tradujo a `event=success` y `method=publickey`, y `session_id` quedó vacío. El [resultado guardado](evidence/ubuntu-ssh-analysis.txt) muestra cuatro éxitos y **cero alertas**.

```powershell
./queries/investigate.ps1 -DataPath ./evidence/ubuntu-ssh-normalized.csv
@(./detection/detect.ps1 -DataPath ./evidence/ubuntu-ssh-normalized.csv).Count
```

Esta primera captura confirma que el análisis admite autenticaciones aceptadas registradas por OpenSSH. El CSV contiene únicamente los cuatro éxitos de esa comprobación.

### Caso positivo real

En la misma VM, OpenSSH registró **cinco rechazos de clave pública** para `labuser` desde `10.0.2.2`, entre **23:51:57 y 23:52:02 UTC del 9 de diciembre de 2026**. El acceso con la clave autorizada a las **23:52:03 UTC** activó **una alerta** `repeated_failures_then_success`, con `failure_count=5`. El éxito ocurrió un segundo después del último fallo según las marcas publicadas, con precisión de un segundo.

Se usó una sola clave de laboratorio no autorizada para los cinco rechazos y la clave autorizada para el éxito. El nivel habitual solo había registrado un cierre anterior a la autenticación. Se configuró `LogLevel VERBOSE` en la VM y se comprobaron las cinco entradas explícitas `Failed publickey`. La prueba mantuvo deshabilitada la autenticación SSH por contraseña. La [guía de Ubuntu](docs/validacion-ubuntu.md#4-reproducir-el-caso-positivo) documenta la captura y cómo delimitar la secuencia mediante el tiempo desde el arranque.

- [Extracto del diario real](evidence/ubuntu-ssh-positive-journal.txt) con las seis entradas de autenticación de la prueba.
- [CSV normalizado](evidence/ubuntu-ssh-positive-normalized.csv) y [resultado de la investigación y la alerta](evidence/ubuntu-ssh-positive-analysis.txt).
- Exportación JSON original guardada en `evidence/private/ubuntu-ssh-positive-boot.jsonl`, con SHA-256 `0950C7C7F88B938DCAB235E4AD37185E858F48486B6B4A99AEFFEEB7ACBFD3B7`.

```powershell
./queries/investigate.ps1 -DataPath ./evidence/ubuntu-ssh-positive-normalized.csv
./detection/detect.ps1 -DataPath ./evidence/ubuntu-ssh-positive-normalized.csv | Format-List
```

## Limitaciones

El caso original usa eventos sintéticos. Las pruebas de Ubuntu usan registros auténticos de accesos controlados y no estiman falsos positivos en producción. La IP puede representar un proxy, NAT o equipo compartido. Un éxito registra que se aceptó una autenticación. La persona y su actividad posterior siguen sin determinarse. La regla puede alertar varias veces si hay varios éxitos en una ventana y deja fuera secuencias sin éxito confirmado, intentos repartidos entre orígenes y eventos con la misma marca temporal que el éxito. El análisis compara las IP como texto y espera una representación uniforme.

## Medidas recomendadas

En un caso real: preservar logs, revisar actividad de la sesión y cambios, confirmar con el propietario de `deploy` y correlacionar la IP con VPN, DHCP o inventario. Después, aplicar autenticación por llaves, limitar exposición de SSH y mantener una alerta por fallos seguidos de éxito. Estas acciones se proponen para un servidor real; el CSV no demuestra un compromiso.

## Reproducción y evidencias

Guardar la versión de PowerShell, los comandos, las salidas de texto y el hash del CSV. Para una entrevista sirven tres capturas recortadas: línea temporal, alerta y salida de pruebas. Los archivos actuales de `evidence/` son salidas de Codex. Al repetir el ejercicio, añadir salidas propias con fecha y conservar las exportaciones reales en `evidence/private/`.

| Carpeta | Contenido |
|---|---|
| `data/` | Datos sintéticos en UTC |
| `lib/` | Lectura, validación y correlación comunes |
| `queries/` y `detection/` | Investigación y regla |
| `tests/` | Casos reproducibles y comprobaciones de borde |
| `evidence/` | Salidas que acompañan el análisis |
| `docs/` | Clase práctica y validación en Ubuntu |

## Demostración de tres minutos

1. **0:00–0:30:** presentar alerta, fuente sintética y pregunta.
2. **0:30–1:30:** ejecutar `queries/investigate.ps1` y mostrar cuenta, IP y línea temporal.
3. **1:30–2:15:** explicar el éxito `S-104`, lo que acredita y lo que falta para atribuirlo.
4. **2:15–2:45:** ejecutar la detección y contrastar los dos casos.
5. **2:45–3:00:** mostrar la evidencia de Ubuntu y explicar sus límites y las medidas recomendadas.
