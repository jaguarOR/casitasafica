// Utilidades compartidas
(function () {
  const cfg = window.CS_CONFIG || {};
  if (!cfg.supabaseUrl || cfg.supabaseUrl.includes("TU-PROYECTO")) {
    document.addEventListener("DOMContentLoaded", () => {
      document.body.insertAdjacentHTML(
        "afterbegin",
        '<div class="aviso">⚠️ Falta configurar <code>config.js</code> con tu proyecto de Supabase.</div>'
      );
    });
  }
  const sb = window.supabase.createClient(cfg.supabaseUrl || "http://x", cfg.supabaseAnonKey || "x", {
    auth: { persistSession: false },
  });

  const MENSAJES = {
    YA_REGISTRADA: "Este teléfono ya tiene tarjeta. Pide en la barra que te la recuperen 💜",
    TELEFONO_INVALIDO: "Revisa tu número de teléfono (10 dígitos).",
    NOMBRE_INVALIDO: "Escribe tu nombre.",
    PIN_INCORRECTO: "Clave de staff incorrecta.",
    SIN_SELLOS: "Todavía no completa los sellos.",
    NO_EXISTE: "Esa tarjeta no existe.",
    CANTIDAD_INVALIDA: "Cantidad inválida.",
  };

  async function rpc(fn, args) {
    const { data, error } = await sb.rpc(fn, args);
    if (error) {
      const code = Object.keys(MENSAJES).find((k) => (error.message || "").includes(k));
      const e = new Error(code ? MENSAJES[code] : "Error de conexión, intenta otra vez.");
      e.code = code;
      throw e;
    }
    return data;
  }

  const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

  function store(kind, key, val) {
    try {
      const s = kind === "session" ? sessionStorage : localStorage;
      if (val === undefined) return s.getItem(key);
      if (val === null) s.removeItem(key);
      else s.setItem(key, val);
    } catch (_) {
      return null;
    }
  }

  // Dibuja los círculos de sellos + el de bebida gratis
  function pintarSellos(el, sellos, meta) {
    el.innerHTML = "";
    for (let i = 0; i < meta; i++) {
      const d = document.createElement("div");
      d.className = "sello" + (i < sellos ? " lleno" : "");
      d.textContent = i < sellos ? "🍸" : i + 1;
      el.appendChild(d);
    }
    const g = document.createElement("div");
    g.className = "sello gratis" + (sellos >= meta ? " listo" : "");
    g.textContent = "GRATIS";
    el.appendChild(g);
  }

  function linkTarjeta(token) {
    return new URL("tarjeta.html?t=" + token, location.href).href;
  }

  window.CS = { rpc, UUID_RE, store, pintarSellos, linkTarjeta };
})();
