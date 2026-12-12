# Clase práctica de investigación SSH

## 1. De un archivo a una pregunta

En Windows, abre PowerShell 7 en la raíz del proyecto. Ejecuta `Import-Csv ./data/ssh_events.csv | Select-Object -First 1`. Cada fila se convierte en un objeto. En Java sería parecido a leer una lista de objetos con campos de texto. `timestamp_utc` permite ordenar, `host` indica el servidor, `account` la cuenta y `source_ip` el origen visto por ese servidor. `method` describe cómo se presentó la credencial. `session_id` permite asociar el éxito y el cierre en este CSV.

Calcula el SHA-256 con `Get-FileHash ./data/ssh_events.csv -Algorithm SHA256`. Compara el resultado con el README para comprobar que analizas el mismo archivo. El hash identifica los bytes del archivo. La procedencia sintética la documentamos por separado.

## 2. Reconstruir qué pasó

Ejecuta `./queries/investigate.ps1`. Empieza por los eventos de `deploy` y busca el último fallo, el éxito y el cierre. Los dos últimos comparten `S-104`. Resta 09:01:30 a 09:02:04 y obtendrás 34 segundos. Compara esa secuencia con los dos fallos de `ana`.

El script carga `lib/ssh-events.ps1` con un punto seguido de un espacio, lo que deja sus funciones disponibles en ese script. `Read-SshEvents` exige las columnas y fechas del formato de trabajo. Convierte la hora a un valor temporal antes de ordenar y de medir intervalos. La consulta agrupa eventos por servidor, cuenta e IP. `Format-Table` prepara la salida para que una persona la lea en la terminal.

## 3. Pasar de la investigación a una regla

Ejecuta `./detection/detect.ps1 | Format-List`. En la función compartida `Get-SshSuccessCorrelation`, cada éxito abre una ventana hacia atrás. Solo se cuentan los fallos del mismo servidor, cuenta e IP. El inicio de la ventana se incluye y el instante del éxito se excluye. Una cuenta Linux distingue mayúsculas y minúsculas. El detector aplica el umbral y devuelve una alerta por cada éxito que lo supera o iguala.

Ejecuta `./tests/verify.ps1`. Prueba primero los casos `deploy` y `ana` por separado. Luego coloca un fallo justo en el límite de cinco minutos y añade eventos que se deben excluir. Por último comprueba que una fecha inválida produce un error comprensible. Los datos temporales se eliminan al terminar.

Prueba `./detection/detect.ps1 -Threshold 2 | Format-List`. En este conjunto, el cambio también debe alertar para `ana`. Explica qué gana el umbral y qué ruido introduce. Documenta el recuento antes y después y valida cualquier cambio de producción con un volumen representativo de actividad normal.

## 4. Explicar el hallazgo en una entrevista

Presenta esta secuencia de tres minutos.

1. **0:00–0:30.** Expón la alerta y señala que el CSV fue elaborado para el ejercicio.
2. **0:30–1:30.** Ejecuta la consulta y destaca el intervalo de 34 segundos.
3. **1:30–2:15.** Muestra `S-104` y explica cómo usarías VPN, DHCP o el inventario para investigar el origen. Para saber qué hizo la sesión necesitarías registros de auditoría o del equipo.
4. **2:15–2:45.** Ejecuta la prueba. Explica por qué el error habitual queda por debajo de cinco fallos.
5. **2:45–3:00.** Resume qué preservarías y qué comprobarías con el propietario de la cuenta.
