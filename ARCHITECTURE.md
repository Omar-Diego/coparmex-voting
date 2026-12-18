# Coparmex Voting — Arquitectura y Reglas del Proyecto

## 1. Objetivo
Reemplazar Slido por una plataforma propia (sin costo de licencias) basada en **Decidim 0.32.3** para gestionar votaciones por estado/cámara (hasta 32 localidades):

- Votación percibida como anónima para los votantes (sin requerir criptografía verificable tipo Helios; no es problema que el propietario/admin pueda auditar registros).
- Prioridad en **validación de correos / censos CSV** (1 voto por persona autorizada por estado) y buena interfaz de usuario.
- Crecimiento por estado **bajo demanda**: conforme contrata cada estado se crea su espacio y aparece en el sitio global.

## 2. Regla Base del Repositorio
- Este proyecto es una **app Rails generada con Decidim (`decidim 0.32.3`)**, no un fork del monorepo `decidim/decidim`. Esto permite mantener actualizaciones limpias y prender/apagar módulos desde el `Gemfile`.
- **Seguridad (repo público):** nunca subir `.env*`, `.rbenv-vars`, `config/*.key`, credenciales SMTP ni archivos CSV de padrones/votantes.

## 3. Fases de Implementación

### Fase 1 — Validación base (ACTUAL)
- App estándar de Decidim `0.32.3` con `decidim-elections` habilitado.
- Levantada localmente para verificar flujo completo (organización, `/system`, `/admin`, creación de espacios y votaciones).

### Fase 2 — Recorte a Elecciones y Modelo por Estado (después de validar Fase 1)
1. **Ocultar módulos no usados a usuarios finales y admins estatales:**
   - Mantener `gem "decidim", "0.32.3"` y `gem "decidim-elections", "0.32.3"` en `Gemfile` (en `0.32.3`, `decidim-core`, `decidim-assemblies` y `decidim-dev` acoplan constantes y traducciones de `decidim-participatory_processes` y `decidim-comments`).
   - Ocultar **Procesos participativos** mediante la **Menu API oficial de Decidim** (`Decidim.menu ... { |menu| menu.remove_item :participatory_processes }`) en `config/initializers/decidim_menus.rb`.
   - Mantener `Decidim.component_registry` intacto para no romper registros existentes y permitir que el Propietario active módulos por estado (ej. `Debates`) sin tocar código; los usuarios finales y `Assembly Admin` solo ven los componentes activados en su estado.
2. **Etiquetas "Asambleas" → "Estados":**
   - Sobrescribir textos en `config/locales/es.yml` sin modificar el núcleo de Decidim.
3. **Altas bajo demanda por estado:**
   - El **Propietario** (`Admin de Organización`) crea un Estado (`Assembly`) cuando contrata (ej. Querétaro primero, luego Jalisco) y asigna a su responsable como **`Assembly Admin`**.
   - Cada usuario entra al portal global, selecciona su estado y ve únicamente lo de ese estado.
4. **Módulos diferenciados por estado (funcionalidades contratadas):**
   - Override de permisos (~15 líneas): revocar `:create` y `:destroy` sobre `Decidim::Component` para `Assembly Admin`.
   - El Propietario activa únicamente los componentes contratados en cada estado (ej. Querétaro: `Elecciones` + `Debates`; Jalisco: solo `Elecciones`).
   - Al no tener botón "Agregar componente", el admin de Jalisco solo ve `Elecciones` y no ve módulos no contratados.
5. **Proteger nombre y URL del estado:**
   - Override de permisos/formulario (~15 líneas): impedir que `Assembly Admin` edite `title` y `slug` del estado (solo editable por el Propietario).

## 4. Riesgos Operativos a Resolver Antes de Producción
- **SMTP:** usar proveedor confiable (SES, Postmark, Brevo o SMTP institucional) para evitar límites diarios bajos o correos de validación en spam.
- **Cuentas globales vs. voto por estado:** las cuentas de usuario en Decidim son globales por organización; el control estricto de quién puede votar en cada estado se aplica mediante el **censo CSV** de cada elección.
- **Permisos de `decidim-elections`:** verificar en código real de Decidim `0.32.3` que revocar `:create` en `Decidim::Component` para `Assembly Admin` no bloquee pantallas internas de administración de elecciones.
