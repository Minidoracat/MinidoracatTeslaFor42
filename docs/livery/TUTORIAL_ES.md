# Tutorial: crea un Cybertruck policial blanco y negro

[English](TUTORIAL.md)

Esta guía te lleva desde una plantilla vacía hasta ver el coche en el juego. Las reglas completas de cada campo están en la [guía del autor](README.md); aquí solo recorremos el proceso una vez.

![Resultado: un Cybertruck policial blanco y negro en el juego, junto a un Cybertruck de fábrica](tutorial/result.jpg)

Hay dos maneras de hacer una decoración:

- **Solo un color nuevo**: elige un color, ponle nombre a la decoración y descarga. Sin editor de imágenes ni plantillas. El Cybertruck rosa de aquí abajo lleva un minuto.
- **Con gráficos**: pinta sobre las plantillas del coche en un editor de imágenes y suelta las imágenes en la herramienta. Los pasos 1 a 6 hacen así el coche de policía.

Los accesorios (luces de emergencia, parachoques de empuje, letrero de taxi) tampoco necesitan editor de imágenes: puedes añadirlos a un color liso.

## Qué necesitas

- Project Zomboid Build 42 con [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) suscrito (`42.22.2-0.16.0` o posterior).
- Solo para gráficos: un editor de imágenes con capas que guarde PNG transparente (sirven Krita, GIMP, Photopea o Photoshop).
- Para probar los gráficos sin dibujar, descarga las cinco vistas de ejemplo
  ([izquierda](tutorial/sample/left.png), [derecha](tutorial/sample/right.png), [superior](tutorial/sample/top.png), [frontal](tutorial/sample/front.png), [trasera](tutorial/sample/rear.png)) y salta al paso 3.

## Inicio rápido: un Cybertruck rosa, sin dibujar

Abre la herramienta: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Funciona en tu navegador y no sube nada a ningún sitio. El idioma, el tema claro / oscuro y este tutorial están arriba a la derecha (en el **Menú** en una pantalla estrecha).

![Un Cybertruck rosa llamado Pink, listo para descargar](tutorial/es/solid.png)

1. En **Vehículo y pintura**, **Modelo**: elige `Tesla Cybertruck (Cyberbeast)`.
2. Haz clic en el color **Personalizado** y escribe `#EE91AF`. La vista previa se vuelve rosa. Deja el **Acabado de la pintura** con el que empieza el coche.
3. **Gráficos y accesorios (opcional)** indica «Pintura lisa · sin imágenes»: déjalo cerrado.
4. En **Nombre y descarga**, **Nombre en el juego**: escribe `Pink`.
5. La herramienta rellena los ID por ti: un Mod ID como `Paint_7K3M9Q` (`Paint_` y seis letras o dígitos al azar) y el sufijo del ID de la decoración `L01`. El ID del vehículo bajo la vista previa queda como `Base.Paint_7K3M9Q_Cybertruck_L01`. Puedes cambiarlos en **Personalizar IDs y nombre del MOD** antes de añadir la decoración a la lista o descargarla (el paso 4 muestra cómo).
6. Haz clic en **Descargar paquete MOD (.zip)** y luego instala y genera el coche como en los pasos 5 y 6.

## Paso 1: elige el coche y la pintura, y descarga las plantillas

![Paso 1 en pantalla](tutorial/es/step1.png)

1. **Modelo**: elige `Tesla Cybertruck (Cyberbeast)`.
2. **Color base (zonas sin pintar)**: haz clic en `Negro Stealth`. Todo lo que no pintes tendrá este color, así que un coche de policía blanco y negro solo necesita pintar las partes blancas. Cada color muestra su nombre y su código hexadecimal; también puedes elegirlos con el teclado.
3. **Acabado de la pintura**: elige `Brillante` (el Cybertruck empieza en `Acero inoxidable`).
4. En **Gráficos y accesorios (opcional)**, abre **Añadir gráficos · plantillas y PNG**.
5. Haz clic en **Descargar 5 plantillas de líneas (.zip)** y descomprímelo. Obtendrás `cybertruck_template_left.png` y las plantillas derecha, superior, frontal y trasera. Este zip es solo para dibujar: no es un MOD y no se instala.

## Paso 2: pinta sobre las plantillas

Una plantilla tiene este aspecto. La carrocería (zona clara) es donde se aplica la pintura; los cristales, luces, ruedas y molduras gris oscuro siguen de fábrica sin importar lo que pintes encima.

![La plantilla de la vista izquierda](tutorial/template-left.png)

Abre la plantilla en tu editor, **crea una capa nueva** y pinta sobre ella:

![Una capa sobre la plantilla: panel blanco en la puerta, POLICE, insignia, LOUISVILLE](tutorial/paint-layers.png)

Cuando termines, **oculta la capa de la plantilla** y guarda como PNG. La imagen guardada solo contiene lo que pintaste; el resto es transparente (la cuadrícula gris de abajo indica transparencia):

![Imagen exportada: solo las partes pintadas, el resto transparente](tutorial/paint-export.png)

Haz lo mismo con las cinco vistas. Ten en cuenta:

- Mantén cada imagen con el tamaño exacto de la plantilla. No la recortes ni la escales.
- La vista derecha muestra el coche desde su lado derecho: escribe el texto al derecho, no en espejo.
- Puedes omitir una vista; ese lado quedará con el color base.
- Haz el texto grande: al menos 64 px de alto en la plantilla, o se verá borroso en el juego.
- Conserva `left`, `right`, `top`, `front` o `rear` en cada nombre de archivo: la herramienta lo usa para colocar cada imagen en su sitio.
- Más detalles en la guía del autor, «[Drawing tips](README.md#drawing-tips)».

## Paso 3: suelta las imágenes, añade accesorios y revisa la vista previa

![Paso 3 en pantalla](tutorial/es/step3.png)

1. En **Añadir gráficos · plantillas y PNG**, arrastra los cinco PNG a la vez sobre **Suelta aquí hasta 5 PNG juntos** (o haz clic en **Elegir archivos** y selecciónalos).
2. Cada imagen cae en su casilla según su nombre. Una casilla también acepta una imagen suelta: arrástrala ahí o pulsa su botón **Examinar**. Si una imagen no tiene el tamaño de la plantilla, su casilla lo avisa y ese lado queda con el color base hasta que la sustituyas.
3. Abre **Añadir accesorios** y elige **Incluir luces de emergencia** para añadir la barra de luces con sirena en el techo; el menú **Color de las lentes** deja **Rojo / azul (policía)** o cambia a **Rojo / rojo (bomberos)** o **Azul / azul (ambulancia)**. Las luces de emergencia y el letrero de taxi comparten el techo, así que eliges uno de los dos o **Sin accesorio de techo** (el Model 3 también ofrece **Incluir letrero de taxi en el techo**). **Incluir parachoques de empuje policial** añade un parachoques delantero (Cybertruck, Model 3, Model Y, Model X); en este ejemplo lo dejamos sin marcar.
4. La vista previa de la derecha se actualiza sola. **Vista 3D** muestra el coche: arrastra para girar, rueda del ratón para acercar, o usa los botones de **Rotación y zoom**. El acabado brillante y mate solo aproximan el aspecto del juego.
5. **Textura plana** muestra toda la textura extendida tal como la usa el juego. Si algo quedó mal colocado, corrígelo en tu editor y vuelve a soltar la imagen.

Cambiar de coche borra las imágenes (cada coche tiene sus propias plantillas); la herramienta pregunta antes.

## Paso 4: ponle nombre y descarga

![Paso 4 en pantalla](tutorial/es/step4.png)

1. **Nombre en el juego**: `Louisville Police` (aparece en la app del teléfono y en el cuadro de instrumentos).
2. Abre **Personalizar IDs y nombre del MOD**. La herramienta ya rellenó un Mod ID y un sufijo; este ejemplo los sustituye:
   - **Sufijo del ID de la decoración**: `Patrol`.
   - **Mod ID**: `MyPoliceTesla`. Solo letras ASCII, dígitos y guiones bajos.
   - **Nombre del MOD (opcional)**: `My Police Tesla`. Los jugadores lo ven en la lista de mods del juego; si lo dejas vacío, usa el Mod ID.
3. El ID del vehículo bajo la vista previa es el ID de este coche en el juego: `Base.MyPoliceTesla_Cybertruck_Patrol`.
4. Haz clic en **Descargar paquete MOD (.zip)**. La línea bajo el botón te recuerda que el coche no aparece solo en el mundo: lo generas después de instalar.

El Mod ID y los ID de vehículos no pueden cambiar después de publicar: cambiarlos convierte los coches de las partidas guardadas en otros vehículos. Cámbialos antes de añadir la decoración a la lista o descargarla por primera vez; después, el paquete los conserva.

Tras la descarga, un recuadro te indica qué hacer:

![El recuadro tras la descarga: descomprimir, activar los dos mods, generar el coche](tutorial/es/done.png)

- Dónde descomprimir y qué archivo comprobar (paso 5), y los dos mods que hay que activar.
- **Genera tu vehículo**: cómo generarlo (paso 6), con el ID del vehículo y un botón **Copiar**.
- Guarda el zip: lo necesitarás para añadir más decoraciones a este paquete más adelante.
- **Ajustar esta decoración y volver a descargar**: cambia algo y descarga de nuevo. El zip sigue teniendo una sola decoración.
- **Añadir a la lista y hacer otra**: mira la sección siguiente.

### Más decoraciones en el mismo paquete

La descarga siempre incluye la decoración en pantalla, pero solo entra en la lista del paquete cuando pulsas **Añadir a la lista y hacer otra**. Para añadir un taxi después del coche de policía:

1. Pulsa **Añadir a la lista y hacer otra**. El coche de policía pasa a la lista y se limpian los nombres; las imágenes y los accesorios se quedan («Se usan los gráficos y accesorios anteriores.»). **Borrar gráficos y accesorios** los vacía.
2. **Modelo**: elige `Tesla Model 3 Performance` y confirma que se borran las imágenes. Elige un color.
3. **Añadir accesorios**: elige **Incluir letrero de taxi en el techo**.
4. **Nombre en el juego**: `City Taxi`. En **Personalizar IDs y nombre del MOD**, **Sufijo del ID de la decoración**: `Taxi`. El Mod ID sigue siendo `MyPoliceTesla`, así que el ID del vehículo es `Base.MyPoliceTesla_Model3_Taxi`.
5. Pulsa **Descargar 2 decoraciones (.zip)**: un único zip contiene los dos coches.

Una decoración nueva sin nombre no se descarga: si cambiaste el color, las imágenes o los accesorios sin ponerles nombre, la herramienta pregunta si quieres **Seguir con el nombre** o **Descargar solo la lista**. Cuando la herramienta elige el sufijo (`L01`, `L02`, etc.), se salta cualquier ID de vehículo que ya esté en la lista, sin distinguir mayúsculas y minúsculas.

## Paso 5: instálalo

Descomprime el zip en `%USERPROFILE%\Zomboid\mods\`. Deberías obtener:

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

Inicia el juego y activa tanto **Tesla Collection** como tu **My Police Tesla** en la lista de mods.

## Paso 6: mira el coche en el juego

Un paquete de decoraciones no hace aparecer sus coches en el mundo por sí solo. Genera uno primero con el ID de vehículo `Base.MyPoliceTesla_Cybertruck_Patrol`:

- Un jugador: inicia el juego en modo debug y usa el generador de vehículos.
- Multijugador: pide a un admin que active los dos mods en el servidor y genere el coche con ese ID.

![El resultado desde cuatro direcciones](tutorial/result.jpg)

Es un Cybertruck en todo lo demás: batería, carga, cuadro de instrumentos, app del teléfono y mejoras funcionan igual que en el coche de fábrica; solo cambia el aspecto. Pulsa V para abrir el menú radial y encender las luces de emergencia y la sirena.

## Más adelante: añade decoraciones al mismo paquete

Guarda el archivo zip. La herramienta no guarda tus decoraciones antiguas; para añadir más coches al paquete otro día necesitas ese zip:

![Añadir a un paquete hecho antes](tutorial/es/step7.png)

1. Abre la herramienta. Muestra el nombre del último zip que descargaste; es solo un recordatorio. Pulsa **Abrir .zip existente** y elige tu zip original, o suéltalo sobre **Suelta aquí tu .zip original para añadir más decoraciones.** Si ya tienes un borrador o una lista, la herramienta te pide que los descargues antes o los descartes.
2. El Mod ID queda bloqueado al del paquete para que los coches que ya existen en las partidas de los jugadores mantengan sus IDs. Para usar otro ID, pulsa **Empezar un paquete nuevo**.
3. Las decoraciones antiguas salen primero en la lista, marcadas como «Cargado de» y el nombre del zip, con sus ID de solo lectura. No se pueden renombrar ni quitar una a una: sus coches en las partidas guardadas se transformarían en otros coches.
4. Crea la nueva decoración (pasos 1 a 4) y pulsa **Descargar 2 decoraciones (.zip)** (el número cuenta las decoraciones antiguas y las nuevas). Haz una copia de seguridad de la carpeta antigua y descomprime el zip encima de ella en `Zomboid\mods\`. Si editaste `mod.info` o `README.txt` a mano, la herramienta conserva tu versión y enumera las líneas que habría añadido; los demás archivos que metiste en el paquete vuelven intactos.

No empieces en su lugar un paquete nuevo con el mismo Mod ID: un zip sin las decoraciones antiguas sustituiría la carpeta antigua y esos coches desaparecerían de las partidas guardadas.

## Decorar un semirremolque

Los mismos pasos sirven para los semirremolques del Semi: en **Modelo**, elige `Tesla Semi 53ft Dry Van Trailer`, `Tesla Semi 28ft Dry Van Trailer` o `Tesla Semi 40ft Container Trailer`. Lo que cambia respecto a un coche:

- El semirremolque de 28 pies y el contenedor de 40 pies necesitan Tesla Collection `42.23.0-0.28.0` o posterior. Las versiones anteriores no tienen estas dos carrocerías y sus decoraciones no funcionan ahí: avísalo donde publiques el paquete.
- Un semirremolque solo tiene un acabado, **Pintura de remolque**, y no admite accesorios.
- **Semirremolque de 28 pies**: se pintan los paneles lisos grandes de los lados, el frente, el techo y las puertas traseras. Los bordes metálicos, los largueros y todo lo que queda por debajo del piso siguen como de fábrica, igual que en el de 53 pies.
- **Contenedor de 40 pies**: se pinta toda la caja, también los cuatro postes de las esquinas; solo el chasis de debajo sigue como de fábrica. Las muchas líneas verticales de las plantillas lateral y frontal son las ondas de las paredes: pinta por encima sin más.
- Para que tu semirremolque aparezca en el mundo por su cuenta, añádelo a su propia tabla: guía del autor, «[Semi and trailer](README.md#semi-and-trailer)».

## Siguiente

- Hacer que el coche aparezca en el mundo por su cuenta (por ejemplo en el aparcamiento de una comisaría): guía del autor, «[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)».
- Lee antes de publicar en Workshop: «[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)» y «[6. Licence](README.md#6-licence)».
- La decoración no aparece o el coche no se comporta como un Tesla: busca `livery <id> refused` en `console.txt`; los motivos están en la sección 2 de la guía del autor.
