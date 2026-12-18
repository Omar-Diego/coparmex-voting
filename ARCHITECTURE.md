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

### Fase 1 — Validación base (COMPLETADA)
- App estándar de Decidim `0.32.3` con `decidim-elections` habilitado.
- Levantada localmente para verificar flujo completo (organización, `/system`, `/admin`, creación de espacios y votaciones con censo CSV).

### Fase 2 — Recorte a Elecciones y Modelo por Estado (IMPLEMENTADA)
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
   - Override de permisos en `config/initializers/decidim_state_admin_permissions.rb`: revocar `:create`, `:destroy`, `:soft_delete`, `:manage_trash` y `:restore` sobre `:component`, bloquear `:global_moderation` y `:newsletter`, y limitar el listado de estados en `/admin/assemblies` únicamente a los asignados al `Assembly Admin` (`!user.admin?`).
   - El Propietario activa únicamente los componentes contratados en cada estado (ej. Querétaro: `Elecciones` + `Debates`; Jalisco: solo `Elecciones`).
   - Al no tener botón "Agregar componente" ni acciones de borrado/papelera, el admin de Jalisco solo ve y gestiona `Elecciones`.
5. **Proteger nombre y URL del estado:**
   - Override en servidor (`config/initializers/decidim_state_identity_protection.rb`, protegiendo `AssembliesController#assembly_params` y `UpdateAssembly#attributes`) y bloqueo visual en `app/views/decidim/assemblies/admin/assemblies/edit.html.erb` para impedir que `Assembly Admin` edite `title` y `slug` del estado (solo editable por el Propietario).

### Fase 3 — Preparación a Producción y Pulido (SIGUIENTE, después de mergear Fase 2)
1. **Producción y envío de correos (SMTP):**
   - Configurar variables de entorno de producción, proveedor SMTP confiable (SES, Postmark, Brevo o SMTP institucional), ActiveJob/Redis y despliegue con BD limpia (sin datos semilla).
2. **Branding y portada del portal Coparmex:**
   - Configurar logo, colores y página de inicio centrada en la selección de Estado (desactivar bloques de inicio no usados como Procesos destacados).
3. **Simplificación opcional del panel estatal:**
   - Ocultar pestañas internas no usadas por admins estatales (*Miembros*, *Adjuntos*, *Moderaciones*) y ajustar textos menores en `config/locales/es.yml` (ej. `"Administradora"` → `"Administrador"`).

## 4. Riesgos Operativos a Resolver Antes de Producción
- **SMTP:** usar proveedor confiable (SES, Postmark, Brevo o SMTP institucional) para evitar límites diarios bajos o correos de validación en spam.
- **Cuentas globales vs. voto por estado:** las cuentas de usuario en Decidim son globales por organización; el control estricto de quién puede votar en cada estado se aplica mediante el **censo CSV** de cada elección.
- **Permisos de `decidim-elections` (VERIFICADO):** comprobado en `decidim-elections 0.32.3` (`Decidim::Elections::Admin::Permissions` solo usa sujetos `:election`, `:election_question` y `:census`) y cubierto por pruebas automatizadas en `test/models/phase2_state_model_test.rb`.
