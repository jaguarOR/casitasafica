# Casita Sáfica · Tarjeta de lealtad 🍸💜

Compra 5 bebidas → la 6ta es gratis. Página web: **nadie instala nada** y **cuesta $0**.

| Página | Para quién | Qué hace |
|---|---|---|
| `index.html` | Clientas (QR en la barra) | Registro con nombre y teléfono → crea su tarjeta |
| `tarjeta.html` | Clientas | Su tarjeta con sellos y su código QR. Se actualiza sola |
| `barra.html` | Staff (con clave) | Escanea el QR, suma sellos, canjea la bebida gratis y busca por teléfono |

**Stack gratis:** Supabase (base de datos, plan Free) + Netlify o Cloudflare Pages (hosting de los archivos de `web/`).

---

## Puesta en marcha (unos 20 minutos)

### 1. Base de datos (Supabase)
1. Crea una cuenta en https://supabase.com y luego un proyecto nuevo (plan **Free**).
2. Entra a **SQL Editor → New query**, pega todo `supabase/schema.sql` y dale **Run**.
3. **Cambia la clave del staff** (la que trae por defecto es `cambia-esta-clave`). Corre esto en el SQL Editor:
   ```sql
   update ajustes set valor = extensions.crypt('TU-CLAVE-LARGA-AQUI', extensions.gen_salt('bf'))
   where clave = 'pin_staff';
   ```
   Usa una clave de **10 caracteres o más**, por ejemplo `sabado-rosa-2026`.
4. En **Project Settings → API**, copia el **Project URL** y la llave **anon public**.

### 2. Configura la web
Edita `web/config.js` y pega ahí la URL y la llave anon.

### 3. Publica gratis
- **Netlify:** https://app.netlify.com/drop y arrastra la carpeta `web/`. Listo.
- O **Cloudflare Pages:** sube la carpeta `web/`.

Vas a tener algo como `https://casitasafica.netlify.app`.

### 4. Imprime el QR para la barra
Genera un QR que apunte a `https://TU-SITIO/index.html` (con cualquier generador gratis) y ponlo en la barra con algo como: *"Saca tu tarjeta: 5 bebidas = la 6ta gratis"*.

### 5. El staff
En el celular de la barra abre `https://TU-SITIO/barra.html`, mete la clave y agrégalo a la pantalla de inicio.
El navegador va a pedir permiso de cámara: acéptalo.

---

## Cómo funciona en el evento
1. La clienta escanea el QR de la barra, se registra y le aparece su tarjeta. Ella la guarda con "Agregar a inicio".
2. Cuando compra: muestra su tarjeta, la bartender escanea y toca **+1** (o +2 o +3 si pidió varias). El sello aparece en el teléfono de la clienta en segundos.
3. Con 5 sellos sale el aviso 🎉 y la bartender toca **Canjear bebida gratis**. Se le descuentan 5 sellos.
4. Si alguien pierde su tarjeta, el staff la busca por teléfono y toca **Copiar link** para mandárselo por WhatsApp.

Para cambiar la meta (por ejemplo a 8 sellos):
```sql
update ajustes set valor = '8' where clave = 'meta_sellos';
```

Para ver estadísticas (en el SQL Editor):
```sql
select count(*) clientas, sum(sellos) sellos_activos, sum(canjes) bebidas_regaladas from clientas;
select date(creado) dia, tipo, sum(cantidad) from movimientos group by 1,2 order by 1 desc;
```

---

## ⚠️ Importante: Supabase Free se "duerme"
Si el proyecto pasa **7 días sin actividad**, Supabase lo pausa. Tus datos **no se pierden**, pero la página deja de funcionar hasta que lo reactives.
- **Antes de cada evento** entra al dashboard de Supabase y, si está pausado, dale **Restore**.
- O automatízalo: sube el proyecto a GitHub, agrega los secretos `SUPABASE_URL` y `SUPABASE_ANON_KEY`, y el archivo `.github/workflows/mantener-activo.yml` lo mantiene despierto solo.

## Seguridad (resumen)
- La llave "anon" es pública a propósito. Las tablas están bloqueadas y solo se puede usar a través de funciones.
- Solo quien tiene la clave del staff puede sumar o canjear sellos. Cada intento fallido tarda 1 segundo, para frenar a quien quiera adivinarla.
- Cada movimiento queda registrado en la tabla `movimientos`.
- La clave del staff vive en la sesión del navegador y se borra al cerrar la pestaña o con "Cerrar sesión".
