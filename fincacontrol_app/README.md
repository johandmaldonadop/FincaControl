# 📱 FincaControl App (Flutter Android — Iteración 1 / Fase C)

Aplicación móvil en **Flutter 3.50.1** conectada a la API REST `/api/v1` (**FastAPI + SQLite Cloud**) y respaldada localmente por **SQLite de 3 tablas (`sqflite`)** + estructuras en memoria `O(1)` y `FIFO`.

---

## ✅ Alcance Implementado en esta Primera Entrega
1. **Arquitectura en 3 capas (`domain`, `data`, `ui`)** + SQLite local (`cache_padron_activo`, `cache_referencia_resumen`, `cola_envios_campo`) + `Map<String, AnimalCache>` (`O(1)`), `Set<String>` (`O(1)`) y `Queue<OperacionColaCampo>` (`FIFO`).
2. **Pantalla Inicial de Iniciar Sesión (`LoginScreen`)** con selector de IP del servidor (`10.0.2.2:8000` emulador / `192.168.1.101:8000` celular Wi-Fi / `127.0.0.1:8000` local) y prueba de roles en 1 toque.
3. **Estructura Android (`AppShellScreen`)** con **Panel Lateral Izquierdo (`☰`)**, conmutador interactivo **En Línea / Sin Señal** y barra inferior adaptada por rol.
4. **Vistas del Rol `ADMINISTRADOR`:**
   * **`📊 Inicio (Admin)`:** Arranca con *Estado Actual de la Finca* (`2×2` KPIs reales desde SQLite Cloud), *Módulos de Gestión* (`2` columnas en teléfono / `4` en tablet) y *Alertas Prioritarias de Manejo*. *(Caja y Costos y Bitácora quedan pendientes para la siguiente iteración).*
   * **`👥 Usuarios y Roles` (`HU-21`):** Alta de personal con **`Cargo en la Finca` de escritura libre** + sugerencias rápidas, cambio de PIN y suspensión lógica (`activo = false`) sin borrar historial.
   * **`⚙️ Configuración de Finca`:** Parámetros maestros, Hierro Oficial y creación de nuevas razas personalizadas en SQLite Cloud.
5. **Vista Principal del Rol `OPERADOR` (`📱 Terminal de Campo`):**
   * Buscador instantáneo en corral con chips rápidos y semáforo sanitario verde/rojo sobre caché SQLite local (`O(1)`), las 4 tarjetas grandes de faena y prueba real de captura + sincronización FIFO de la **Cola Offline Local**.

---

## 🚀 Cómo Ejecutar y Probar la App

### 1. Asegúrate de tener el servidor Backend encendido:
```powershell
cd ..\backend
.\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000
```

### 2. Ejecutar la app en tu Celular Android (por USB), Emulador o Chrome:
```powershell
cd fincacontrol_app
# En celular Android conectado por USB o Emulador encendido:
flutter run

# O para previsualizar rápido en Chrome sin emulador:
flutter run -d chrome
```
> **Nota importante si usas tu celular físico por Wi-Fi:** En la pantalla de Inicio de Sesión toca arriba a la derecha **`Servidor API`** y elige **`📱 Celular Wi-Fi (192.168.1.101)`** (asegurándote de estar en la misma red Wi-Fi que tu PC).
