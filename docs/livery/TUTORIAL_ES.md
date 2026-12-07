# Tutorial: crea un Cybertruck policial blanco y negro

[English](TUTORIAL.md)

Esta guía te lleva desde una plantilla vacía hasta ver el coche en el juego. Las reglas completas de cada campo están en la [guía del autor](README.md); aquí solo recorremos el proceso una vez.

![Resultado: un Cybertruck policial blanco y negro en el juego, junto a un Cybertruck de fábrica](tutorial/result.jpg)

## Qué necesitas

- Project Zomboid Build 42 con [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) suscrito (`42.22.2-0.16.0` o posterior).
- Un editor de imágenes con capas que guarde PNG transparente (sirven Krita, GIMP, Photopea o Photoshop).
- Para probar la herramienta sin dibujar, descarga las cinco vistas de ejemplo
  ([izquierda](tutorial/sample/left.png), [derecha](tutorial/sample/right.png), [superior](tutorial/sample/top.png), [frontal](tutorial/sample/front.png), [trasera](tutorial/sample/rear.png)) y salta al paso 3.

## Paso 1: elige el coche y descarga las plantillas

Abre la herramienta: <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Funciona en tu navegador y no sube nada a ningún sitio. El idioma y el tema claro / oscuro están arriba a la derecha.

![Paso 1 en pantalla](tutorial/es/step1.png)

1. **Modelo**: elige `Tesla Cybertruck (Cyberbeast)`.
2. **Color base (zonas sin pintar)**: elige `Negro Stealth`. Todo lo que no pintes tendrá este color, así que un coche de policía blanco y negro solo necesita pintar las partes blancas.
3. **Acabado de la pintura**: elige `Brillante` (el Cybertruck empieza en `Acero inoxidable`).
4. Haz clic en **Descargar 5 plantillas de líneas (.zip)** y descomprímelo. Obtendrás `cybertruck_template_left.png` y las plantillas derecha, superior, frontal y trasera.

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

## Paso 3: suelta las imágenes y revisa la vista previa

![Paso 3 en pantalla](tutorial/es/step3.png)

1. Arrastra los cinco PNG a la vez sobre **Suelta aquí hasta 5 PNG juntos** (o haz clic en **Elegir archivos** y selecciónalos).
2. Cada imagen cae en su casilla según su nombre. Una casilla también acepta una imagen suelta: arrástrala ahí o pulsa su botón **Examinar**.
3. Marca **Incluir luces de emergencia** para añadir la barra de luces con sirena en el techo; el menú **Color de las lentes** de debajo deja **Rojo / azul (policía)** o cambia a **Rojo / rojo (bomberos)** o **Azul / azul (ambulancia)**. La fila siguiente, **Incluir parachoques de empuje policial**, añade un parachoques delantero (Cybertruck, Model 3, Model Y, Model X); en este ejemplo la dejamos sin marcar. El Model 3 también tiene **Incluir letrero de taxi en el techo**.
4. La vista previa de la derecha se actualiza sola. **Vista 3D** muestra el coche: arrastra para girar, rueda del ratón para acercar. El acabado brillante y mate solo aproximan el aspecto del juego.
5. **Textura plana** muestra toda la textura extendida tal como la usa el juego. Si algo quedó mal colocado, corrígelo en tu editor y vuelve a soltar la imagen.

## Paso 4: ponle nombre y descarga

![Paso 4 en pantalla](tutorial/es/step4.png)

1. **Nombre en el juego**: por ejemplo `Louisville Police` (aparece en la app del teléfono y en el cuadro de instrumentos).
2. **Sufijo del ID de la decoración**: por ejemplo `Patrol`.
3. **Mod ID**: por ejemplo `MyPoliceTesla`. Solo letras ASCII, dígitos y guiones bajos.
4. **Nombre del MOD (opcional)**: por ejemplo `My Police Tesla`. Los jugadores lo ven en la lista de mods del juego; si lo dejas vacío, usa el Mod ID.
5. El recuadro inferior muestra el ID de este coche en el juego: `Base.MyPoliceTesla_Cybertruck_Patrol`.
6. Haz clic en **Descargar paquete MOD (.zip)**.
7. Un recuadro verde te indica dónde descomprimirlo y repite el ID del vehículo para generarlo.
8. Para meter más decoraciones en el mismo paquete (del mismo coche o de otro), pulsa **+ Añadir otra decoración al paquete** antes de descargar: esta decoración pasa a la lista, se limpian los dos nombres y preparas la siguiente desde el paso 1. Luego, **Descargar paquete MOD (.zip)** guarda la lista y la decoración en pantalla en un único zip.

El Mod ID y los ID de vehículos no pueden cambiar después de publicar: cambiarlos convierte los coches de las partidas guardadas en otros vehículos. Elígelos bien antes de rellenarlos.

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

Un paquete de decoraciones no hace aparecer sus coches en el mundo por sí solo. Genera uno primero con el generador de vehículos de debug o admin; el ID del vehículo es `Base.MyPoliceTesla_Cybertruck_Patrol`.

![El resultado desde cuatro direcciones](tutorial/result.jpg)

Es un Cybertruck en todo lo demás: batería, carga, cuadro de instrumentos, app del teléfono y mejoras funcionan igual que en el coche de fábrica; solo cambia el aspecto. Pulsa V para abrir el menú radial y encender las luces de emergencia y la sirena.

## Más adelante: añade decoraciones al mismo paquete

Guarda el archivo zip. Para añadir más coches otro día:

![Añadir a un paquete hecho antes](tutorial/es/step7.png)

1. Abre la herramienta y, antes de añadir nada, suelta el zip antiguo sobre **¿Ya tienes un paquete? Suelta aquí su .zip para añadir más vehículos** (o pulsa **Elegir .zip**).
2. El Mod ID queda bloqueado al del paquete para que los coches que ya existen en las partidas de los jugadores mantengan sus IDs. **Vaciar paquete** lo desbloquea.
3. Las decoraciones antiguas salen primero en la lista, marcadas como «Cargado de» y el nombre del zip. No se pueden quitar una a una: sus coches en las partidas guardadas se transformarían en otros coches.
4. Crea la nueva decoración (pasos 1 a 4) y pulsa **Descargar paquete MOD (.zip)**. Descomprímelo encima de la carpeta antigua en `Zomboid\mods\`. Si editaste `mod.info` o `README.txt` a mano, la herramienta conserva tu versión y enumera las líneas que habría añadido; los demás archivos que metiste en el paquete vuelven intactos.

## Siguiente

- Hacer que el coche aparezca en el mundo por su cuenta (por ejemplo en el aparcamiento de una comisaría): guía del autor, «[4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world)».
- Lee antes de publicar en Workshop: «[5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe)» y «[6. Licence](README.md#6-licence)».
- La decoración no aparece o el coche no se comporta como un Tesla: busca `livery <id> refused` en `console.txt`; los motivos están en la sección 2 de la guía del autor.
