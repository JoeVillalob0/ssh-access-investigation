# Validación con registros de una VM Ubuntu

La prueba se ejecutó en una VM Ubuntu 24.04.5 LTS. El README enlaza el extracto del diario, el CSV normalizado y la salida de los scripts. Los pasos de esta guía sirven para reproducirla.

## 1. Confirmar el entorno

En VirtualBox, identifica la VM Ubuntu del laboratorio y abre su consola. Si aún no hay una, prepara una Ubuntu Server LTS dedicada siguiendo la [guía de instalación de Ubuntu](https://ubuntu.com/server/docs/tutorial/basic-installation/). Para las comprobaciones SSH desde la propia VM, usa la interfaz local de Ubuntu. NAT puede servir para actualizaciones. Para este ejercicio se puede prescindir de adaptador puente y de redirección de puertos.

En la consola de Ubuntu, comprueba el sistema y las unidades del servicio.

```bash
cat /etc/os-release
systemctl status ssh.service ssh.socket --no-pager
```

`os-release` identifica la distribución. `systemctl` muestra el servicio y el socket porque la activación puede depender de la instalación. Si no existen, consulta la sección de instalación de [OpenSSH Server de Ubuntu](https://ubuntu.com/server/docs/how-to/security/openssh-server/).

## 2. Consultar el diario

Consulta la última media hora de registros de SSH en UTC.

```bash
sudo journalctl -u ssh.service --since '30 minutes ago' --utc --no-pager -o short-iso
```

En la VM de este proyecto, `id -Gn` confirmó que `labuser` pertenece a `adm`, y pudo leer el diario directamente con `journalctl`. Se usó un intervalo de diez minutos para recoger la evidencia de las conexiones de verificación.

`-u` filtra la unidad, `--since` acota la búsqueda y `-o short-iso` muestra marcas de tiempo fáciles de transcribir. Si la búsqueda está vacía, revisa el intervalo, los permisos, la unidad y si hubo actividad SSH. Si ya puedes autenticarte con tu cuenta de prácticas, una conexión local correcta a `localhost` basta para comparar el formato del éxito. Usa los ejemplos sintéticos para probar el umbral sin cambiar la política de autenticación de la VM. [Manual de journalctl](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html).

## 3. Traducir eventos y guardar evidencia

Identifica el servidor, hora UTC, cuenta, origen, método y resultado. Una entrada de autenticación aceptada pasa a `success` y una de autenticación rechazada a `failed`. Si ves varias líneas relacionadas con el mismo intento, usa un único evento por intento al transcribir. Usa `session_closed` solo cuando observes un cierre asociado. Deja `session_id` vacío si no puedes obtener un identificador fiable. Si el registro solo indica una conexión cerrada, esa línea demuestra la desconexión y hace falta evidencia adicional para clasificar el intento.

Conserva el registro original en privado. Para publicar, usa una copia con valores de ejemplo y conserva la correspondencia de forma consistente. Guarda el comando, el intervalo, la versión de Ubuntu y una captura con los campos que apoyan tu conclusión. Usa un CSV aparte con las mismas columnas y pasa su ruta a `./queries/investigate.ps1 -DataPath <ruta>`. Una autenticación correcta aislada debe aparecer en la línea temporal y su recuento previo puede ser cero. Los resultados se anotan al observarlos.

## 4. Reproducir el caso positivo

1. En tu VM desechable y con una cuenta de laboratorio, ofrece una clave de prueba que no esté autorizada. Comprueba en Windows que el cliente devuelve `Permission denied (publickey)`. En Ubuntu, comprueba el motivo en el diario. Una línea `Connection reset … [preauth]` indica que la conexión se cerró antes de autenticar. También podría deberse a red o a que el cliente desistió, así que queda fuera de esta regla.
2. Si el nivel habitual de OpenSSH no deja constancia explícita del rechazo de clave, configura `LogLevel VERBOSE` en un archivo de `/etc/ssh/sshd_config.d/` con una cuenta administradora de la VM. Valida la sintaxis con `sudo /usr/sbin/sshd -t` antes de recargar SSH. En esta VM se aplicó el archivo con cloud-init y se verificó la configuración efectiva mediante entradas detalladas del diario. El comando de recarga durante el aprovisionamiento devolvió un error, aunque el servicio quedó activo y emitió las entradas detalladas tras arrancar. [Manual de sshd_config](https://man.openbsd.org/sshd_config.5).
3. En una ventana de cinco minutos, usa la misma cuenta y origen. Haz cinco pruebas con esa misma clave no autorizada y después una conexión normal con la clave autorizada. Deja al menos un segundo entre el último rechazo y el acceso correcto para que ambos se puedan ordenar en el CSV. Comprueba en el diario que cada intento produjo una sola línea `Failed publickey` y que al final aparece `Accepted publickey`.
4. Exporta el diario en Ubuntu con `journalctl -b -u ssh.service --no-pager -o json --output-fields=MESSAGE,_PID,_BOOT_ID,_HOSTNAME`. En este arranque hubo un ajuste del reloj. Se acotó la prueba entre la conexión que tomó la referencia (PID `1145`, excluida) y la conexión final (PID `1222`, incluida), ordenando las entradas por `__MONOTONIC_TIMESTAMP` dentro del mismo `_BOOT_ID`. Este contador ordena las entradas de un mismo arranque aunque se corrija el reloj. Para el CSV se tomó el tiempo UTC de `__REALTIME_TIMESTAMP` de cada entrada del intervalo. [Manual de journalctl](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html).
5. Normaliza únicamente las entradas explícitas de autenticación. Usa `failed` para `Failed publickey`, `success` para `Accepted publickey` y `publickey` como método. El campo `session_id` se deja vacío. En Windows, ejecuta la consulta y la regla contra ese CSV. El artefacto guardado contiene cinco fallos y un éxito. La ejecución comprobada devolvió una alerta.
