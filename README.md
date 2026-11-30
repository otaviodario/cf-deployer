<div align="center">

# ⚡ CF Deployer — Cloudflare Universal Quick Deployer
### Desktop GUI & Automated Deployer for Cloudflare Pages & Cloudflare Workers

🌐 **Language / Idioma:**  
[🇧🇷 Português](#-português) • [🇺🇸 English](#-english) • [🇪🇸 Español](#-español)

</div>

---

# 🇧🇷 Português

Aplicativo desktop leve e pragmático para Windows desenvolvido em **PowerShell (WPF/XAML)**, **Node.js** e **Wrangler**, criado para publicar e atualizar aplicações no **Cloudflare Pages** e no **Cloudflare Workers** com interface visual moderna, arrastar e soltar (Drag & Drop) e **100% livre da dependência do Git**.

O projeto nasceu para eliminar a burocracia de esteiras pesadas de CI/CD, comandos longos de terminal ou o risco de apagar configurações da nuvem acidentalmente ao testar, prototipar ou atualizar serviços em produção com agilidade.

---

### ✨ Principais Recursos

- 🖥️ **Interface Gráfica Moderna (Dark + Cloudflare Orange):** Janela nativa do Windows em WPF sem Electron, leve e responsiva, com execução assíncrona e console de log ao vivo.
- 📦 **Instalador Gráfico & Executável Nativo (`cf-deployer.exe`):**
  - Escolha o nome do aplicativo, a pasta de instalação e se deseja criar atalhos na **Área de Trabalho** e/ou no **Menu Iniciar**.
  - **Modo Atualização Automático:** Se o CF Deployer já estiver instalado no sistema, o instalador detecta o caminho automaticamente e atualiza os arquivos preservando suas preferências (`settings.json`).
  - Também permite gerenciar/recriar os atalhos a qualquer momento pela aba **Sobre**.
- 🌐 **Multi-Serviço Unificado (Pages & Workers):** Alterne em segundos entre deploys de frontend (**Pages**) e backend (**Workers**).
- 🛡️ **Preservação Completa de Bindings & Secrets no Worker:** Antes de enviar o novo script via REST API da Cloudflare, o deployer lê e preserva automaticamente **KV Namespaces, D1 Databases, R2 Buckets, Queues, Services, Variáveis de Ambiente, `compatibility_date`, `compatibility_flags` e Secrets** (`keep_bindings`).
- 🎯 **Drag & Drop + Seletores Visuais:**
  - **Pages:** Arraste uma pasta de build (`dist`, `build`, `public`) ou um `.ZIP` (com extração automática e detecção inteligente de subpasta raiz com `index.html`).
  - **Workers:** Arraste arquivos `.js`, `.ts` ou `.txt`.
- 👥 **Gerenciamento de Conta & Múltiplas Contas:** Exibe a conta conectada na tela inicial com botões para **Atualizar**, **Conectar / Trocar Conta** (`wrangler login`) e **Desconectar** (`wrangler logout`), além de sincronizar a conta escolhida entre todas as telas.
- 🌍 **Multi-Idioma em Tempo Real:** Alterne instantaneamente entre **Português (PT-BR)**, **English** e **Español** na aba **Sobre**.

---

### 🏗️ Arquitetura e Fluxo de Funcionamento

```text
+-------------------------------------------------------------------------+
|                   INTERFACE DESKTOP (cf-deployer.exe)                   |
|                                                                         |
|  [ Pasta / .ZIP (Pages) ]    OU    [ Script .js / .ts / .txt (Worker) ] |
+------------------------------------+------------------------------------+
                                     |
                                     v (Drag & Drop / Botões na GUI WPF)
+-------------------------------------------------------------------------+
|               MOTOR LOCAL (app.ps1 + scripts/cf-bridge.mjs)             |
|                                                                         |
|  1. Execução assíncrona em segundo plano com Console de Log ao vivo     |
|  2. Leitura de sessão e contas via Wrangler Auth + API v4 Cloudflare    |
|  3. Listagem de Projetos Pages e Workers da conta selecionada           |
|  4. [Workers] Snapshot de Bindings, Settings e blindagem de Secrets     |
+------------------------------------+------------------------------------+
                                     |
                    +----------------+----------------+
                    |                                 |
                    v (Fluxo 1: Pages)                v (Fluxo 2: Workers)
+------------------------------------+   +------------------------------------+
|     CLOUDFLARE PAGES (EDGE CDN)    |   |     CLOUDFLARE WORKERS (RUNTIME)   |
|                                    |   |                                    |
|   Extração de .ZIP + Deploy direto |   |   Upload Multipart via REST API    |
|   com CLOUDFLARE_ACCOUNT_ID ativo  |   |   mantendo Recursos e Secrets      |
+------------------------------------+   +------------------------------------+
```

---

### 📂 Estrutura de Arquivos do Repositório

```text
├── instalar.bat                # Abre o instalador gráfico WPF (para instalação via código-fonte)
├── gerar-exe.bat               # Compila apenas o executável local (.exe) com o ícone do projeto
├── gerar-release.bat           # Gera o instalador único empacotado (cf-deployer-setup.exe)
├── app.ps1                     # Controlador principal da interface gráfica WPF
├── logo.png                    # Ícone/Logo do aplicativo
├── gui/
│   ├── main-window.xaml        # Layout principal (Início, Pages, Worker, Sobre)
│   ├── installer-window.xaml   # Layout da janela do instalador gráfico
│   └── i18n.json               # Dicionário de traduções (PT-BR, EN, ES)
├── scripts/
│   ├── cf-bridge.mjs           # Integração Node.js + Wrangler + Cloudflare API v4
│   ├── instalar.ps1            # Lógica do instalador e detector de atualizações
│   ├── build-exe.ps1           # Conversor PNG→ICO e compilador C# do executável
│   └── build-release.ps1       # Empacotador do setup único para GitHub Releases
├── .gitignore                  # Ignora release/, *.exe, settings.json e caches locais
├── LICENSE                     # Licença MIT
└── README.md                   # Documentação do projeto
```

---

### ⚙️ Como Instalar e Usar

#### Pré-requisitos:
* **Windows** 10 ou 11.
* **Node.js** instalado (inclui `npx` para executar o Wrangler automaticamente).

#### Opção 1 — Instalador Único (Recomendado):
1. Acesse a aba **[Releases](../../releases)** deste repositório e baixe o **`cf-deployer-setup.exe`**.
2. Dê **dois cliques** no `cf-deployer-setup.exe` *(caso o Windows SmartScreen exiba aviso por ser um projeto independente sem certificado comercial, clique em Mais informações → Executar assim mesmo)*.
3. Escolha o nome, a pasta de instalação e marque se deseja atalhos na **Área de Trabalho** e/ou **Menu Iniciar**.
4. Clique em **Instalar CF Deployer** e depois em **Abrir CF Deployer**.

#### Opção 2 — Via Código-Fonte:
1. Baixe ou clone este repositório.
2. Dê **dois cliques** em **`instalar.bat`** para abrir o mesmo instalador gráfico.

#### No dia a dia:
1. Na tela **Início**, confira a conta conectada (ou clique em **Conectar / Trocar Conta** para autenticar no navegador).
2. Escolha **Cloudflare Pages** ou **Cloudflare Worker** no menu lateral.
3. Arraste sua pasta/`.zip` (Pages) ou script `.js`/`.ts`/`.txt` (Worker), selecione o destino e clique em **Publicar**.

---

### 🔒 Segurança e Boas Práticas

* **Zero Credenciais Hardcoded:** Nenhum token ou chave de API é salvo no código; toda autenticação utiliza o token OAuth temporário gerenciado localmente pelo Wrangler.
* **Proteção contra Perda de Secrets:** O upload do Worker envia `keep_bindings: ['secret_text', 'secret_key']` e filtra segredos sem valor exposto, evitando erros da API e preservando todos os segredos em produção.
* **Limpeza Automática:** Arquivos temporários de extração de `.zip` e logs de execução não poluem a pasta dos seus projetos.

---
---

# 🇺🇸 English

A lightweight, pragmatic Windows desktop application built with **PowerShell (WPF/XAML)**, **Node.js**, and **Wrangler**, designed to deploy and update **Cloudflare Pages** and **Cloudflare Workers** through a modern GUI with Drag & Drop support and **zero Git dependencies**.

Built to eliminate the overhead of complex CI/CD pipelines, long terminal commands, or the risk of accidentally wiping cloud resources when prototyping, testing, or shipping fast production updates.

---

### ✨ Key Features

- 🖥️ **Modern Desktop UI (Dark + Cloudflare Orange):** Native Windows WPF interface (no Electron bloat), asynchronous execution, and a live output console.
- 📦 **Graphical Installer & Native Executable (`cf-deployer.exe`):**
  - Customize the app name, installation folder, and choose whether to create **Desktop** and/or **Start Menu** shortcuts.
  - **Smart Update Mode:** Automatically detects an existing installation on your system, pre-fills its path, and updates files while preserving `settings.json`.
  - Shortcuts can also be created or updated anytime from the **About** tab.
- 🌐 **Unified Multi-Service (Pages & Workers):** Switch effortlessly between frontend (**Pages**) and backend (**Workers**) deployments.
- 🛡️ **Full Worker Bindings & Secrets Preservation:** Before uploading code via Cloudflare REST API, the deployer inspects and preserves **KV Namespaces, D1 Databases, R2 Buckets, Queues, Service Bindings, Environment Variables, `compatibility_date`, `compatibility_flags`, and Secrets** (`keep_bindings`).
- 🎯 **Drag & Drop + File Pickers:**
  - **Pages:** Drop a build folder (`dist`, `build`, `public`) or `.ZIP` archive (auto-extracted with smart single-subfolder `index.html` detection).
  - **Workers:** Drop `.js`, `.ts`, or `.txt` script files.
- 👥 **Account Management & Multi-Account Sync:** View the currently connected account on the Home screen with **Refresh**, **Connect / Switch Account** (`wrangler login`), and **Disconnect** (`wrangler logout`) actions synced across all tabs.
- 🌍 **Real-Time Multi-Language:** Switch instantly between **Português (PT-BR)**, **English**, and **Español** in the **About** tab.

---

### 🏗️ Architecture & Workflow

```text
+-------------------------------------------------------------------------+
|                    DESKTOP INTERFACE (cf-deployer.exe)                  |
|                                                                         |
|  [ Folder / .ZIP (Pages) ]   OR    [ Script .js / .ts / .txt (Worker) ] |
+------------------------------------+------------------------------------+
                                     |
                                     v (Drag & Drop / GUI Actions)
+-------------------------------------------------------------------------+
|               LOCAL ENGINE (app.ps1 + scripts/cf-bridge.mjs)            |
|                                                                         |
|  1. Non-blocking background execution with live Console output          |
|  2. Session & account lookup via Wrangler Auth + Cloudflare API v4      |
|  3. Pages projects & Workers listing for the selected account           |
|  4. [Workers] Bindings, Settings & Secrets preservation snapshot        |
+------------------------------------+------------------------------------+
                                     |
                    +----------------+----------------+
                    |                                 |
                    v (Flow 1: Pages)                 v (Flow 2: Workers)
+------------------------------------+   +------------------------------------+
|     CLOUDFLARE PAGES (EDGE CDN)    |   |     CLOUDFLARE WORKERS (RUNTIME)   |
|                                    |   |                                    |
|   .ZIP Extraction + Direct Deploy  |   |   Multipart REST API Upload        |
|   using active CLOUDFLARE_ACCOUNT  |   |   retaining Resources & Secrets    |
+------------------------------------+   +------------------------------------+
```

---

### 📂 Repository Structure

```text
├── instalar.bat                # Launches the graphical WPF installer from source
├── gerar-exe.bat               # Compiles a standalone local launcher (.exe) with logo icon
├── gerar-release.bat           # Builds the single-file setup executable (cf-deployer-setup.exe)
├── app.ps1                     # Main WPF GUI controller
├── logo.png                    # Application icon/logo
├── gui/
│   ├── main-window.xaml        # Main window layout (Home, Pages, Worker, About)
│   ├── installer-window.xaml   # Graphical installer window layout
│   └── i18n.json               # Translations dictionary (PT-BR, EN, ES)
├── scripts/
│   ├── cf-bridge.mjs           # Node.js + Wrangler + Cloudflare API v4 bridge
│   ├── instalar.ps1            # Installer logic & existing installation detector
│   ├── build-exe.ps1           # PNG→ICO converter & C# executable compiler
│   └── build-release.ps1       # Single-file GitHub Release packager
├── .gitignore                  # Ignores release/, *.exe, settings.json, and local caches
├── LICENSE                     # MIT License
└── README.md                   # Documentation
```

---

### ⚙️ Installation & Quick Start

#### Prerequisites:
* **Windows** 10 or 11.
* **Node.js** installed (includes `npx` to run Wrangler automatically).

#### Option 1 — Standalone Setup (Recommended):
1. Go to **[Releases](../../releases)** and download **`cf-deployer-setup.exe`**.
2. Double-click `cf-deployer-setup.exe` *(if Windows SmartScreen shows a warning for unsigned open-source software, click More info → Run anyway)*.
3. Choose the app name, destination folder, and check whether to create **Desktop** and/or **Start Menu** shortcuts.
4. Click **Install CF Deployer** and then **Open CF Deployer**.

#### Option 2 — From Source:
1. Clone or download this repository.
2. Double-click **`instalar.bat`** to open the graphical installer.

#### Daily Usage:
1. On **Home**, verify your connected account (or click **Connect / Switch Account** to sign in via browser).
2. Select **Cloudflare Pages** or **Cloudflare Worker** in the sidebar.
3. Drag your folder/`.zip` (Pages) or `.js`/`.ts`/`.txt` script (Worker), select the target, and click **Deploy**.

---

### 🔒 Security & Best Practices

* **Zero Hardcoded Credentials:** No API keys or secrets are stored in the source code; authentication relies dynamically on Wrangler's OAuth session.
* **Secrets Protection:** Worker uploads explicitly include `keep_bindings: ['secret_text', 'secret_key']` and filter out write-only secrets from the bindings array, preventing API validation errors while keeping production secrets intact.
* **Clean Temp Handling:** Temporary `.zip` extraction directories are cleaned automatically after deployment.

---
---

# 🇪🇸 Español

Aplicación de escritorio ligera y pragmática para Windows desarrollada con **PowerShell (WPF/XAML)**, **Node.js** y **Wrangler**, creada para publicar y actualizar aplicaciones en **Cloudflare Pages** y **Cloudflare Workers** mediante una interfaz visual moderna con Arrastrar y Soltar (Drag & Drop) y **100% libre de dependencias de Git**.

Diseñada para eliminar la complejidad de pipelines pesados de CI/CD, comandos largos de terminal o el riesgo de sobrescribir configuraciones en la nube al probar, prototipar o actualizar servicios en producción rápidamente.

---

### ✨ Características Principales

- 🖥️ **Interfaz Gráfica Moderna (Dark + Cloudflare Orange):** Ventana nativa de Windows en WPF (sin Electron), ejecución asíncrona y consola de logs en vivo.
- 📦 **Instalador Gráfico y Ejecutable Nativo (`cf-deployer.exe`):**
  - Elige el nombre de la aplicación, la carpeta de instalación y si deseas crear accesos directos en el **Escritorio** y/o en el **Menú Inicio**.
  - **Modo Actualización Automática:** Detecta si el programa ya está instalado en el sistema, completa la ruta existente y actualiza los archivos preservando `settings.json`.
  - También puedes crear o actualizar los accesos directos en cualquier momento desde la pestaña **Acerca de**.
- 🌐 **Multi-Servicio Unificado (Pages y Workers):** Alterna en segundos entre despliegues de frontend (**Pages**) y backend (**Workers**).
- 🛡️ **Preservación Automática de Bindings y Secrets en Workers:** Antes de subir el script mediante la API REST de Cloudflare, inspecciona y mantiene **KV Namespaces, D1 Databases, R2 Buckets, Queues, Services, Variables de Entorno, `compatibility_date`, `compatibility_flags` y Secrets** (`keep_bindings`).
- 🎯 **Drag & Drop + Selectores Visuales:**
  - **Pages:** Arrastra una carpeta de build (`dist`, `build`, `public`) o un archivo `.ZIP` (con extracción automática y detección inteligente de subcarpeta única con `index.html`).
  - **Workers:** Arrastra archivos `.js`, `.ts` o `.txt`.
- 👥 **Gestión de Cuentas Múltiples:** Muestra la cuenta conectada en Inicio con botones para **Actualizar**, **Conectar / Cambiar Cuenta** (`wrangler login`) y **Desconectar** (`wrangler logout`).
- 🌍 **Multi-Idioma en Tiempo Real:** Cambia instantáneamente entre **Português (PT-BR)**, **English** y **Español** en la pestaña **Acerca de**.

---

### 🏗️ Arquitectura y Flujo de Datos

```text
+-------------------------------------------------------------------------+
|                   INTERFAZ DE ESCRITORIO (cf-deployer.exe)              |
|                                                                         |
|  [ Carpeta / .ZIP (Pages) ]   O    [ Script .js / .ts / .txt (Worker) ] |
+------------------------------------+------------------------------------+
                                     |
                                     v (Drag & Drop / Botones en la GUI)
+-------------------------------------------------------------------------+
|               MOTOR LOCAL (app.ps1 + scripts/cf-bridge.mjs)             |
|                                                                         |
|  1. Ejecución asíncrona en segundo plano con Consola de Logs en vivo    |
|  2. Consulta de sesión y cuentas vía Wrangler Auth + Cloudflare API v4  |
|  3. Listado de proyectos Pages y Workers de la cuenta seleccionada      |
|  4. [Workers] Snapshot de Bindings, Settings y protección de Secrets    |
+------------------------------------+------------------------------------+
                                     |
                    +----------------+----------------+
                    |                                 |
                    v (Flujo 1: Pages)                v (Flujo 2: Workers)
+------------------------------------+   +------------------------------------+
|     CLOUDFLARE PAGES (EDGE CDN)    |   |     CLOUDFLARE WORKERS (RUNTIME)   |
|                                    |   |                                    |
|   Extracción de .ZIP + Deploy      |   |   Upload Multipart vía REST API    |
|   con CLOUDFLARE_ACCOUNT_ID activo |   |   manteniendo Recursos y Secrets   |
+------------------------------------+   +------------------------------------+
```

---

### 📂 Estructura del Repositorio

```text
├── instalar.bat                # Abre el instalador gráfico WPF desde el código fuente
├── gerar-exe.bat               # Compila el ejecutable local (.exe) con el icono del proyecto
├── gerar-release.bat           # Genera el instalador único (cf-deployer-setup.exe)
├── app.ps1                     # Controlador principal de la interfaz gráfica WPF
├── logo.png                    # Icono/Logo de la aplicación
├── gui/
│   ├── main-window.xaml        # Diseño principal (Inicio, Pages, Worker, Acerca de)
│   ├── installer-window.xaml   # Diseño de la ventana del instalador gráfico
│   └── i18n.json               # Diccionario de traducciones (PT-BR, EN, ES)
├── scripts/
│   ├── cf-bridge.mjs           # Puente Node.js + Wrangler + Cloudflare API v4
│   ├── instalar.ps1            # Lógica del instalador y detector de actualizaciones
│   ├── build-exe.ps1           # Conversor PNG→ICO y compilador C# del ejecutable
│   └── build-release.ps1       # Empaquetador del setup único para GitHub Releases
├── .gitignore                  # Ignora release/, *.exe, settings.json y cachés locales
├── LICENSE                     # Licencia MIT
└── README.md                   # Documentación del proyecto
```

---

### ⚙️ Cómo Instalar y Usar

#### Requisitos previos:
* **Windows** 10 u 11.
* **Node.js** instalado (incluye `npx` para ejecutar Wrangler automáticamente).

#### Opción 1 — Instalador Único (Recomendado):
1. Ve a la sección **[Releases](../../releases)** de este repositorio y descarga **`cf-deployer-setup.exe`**.
2. Haz **doble clic** en `cf-deployer-setup.exe` *(si Windows SmartScreen muestra un aviso por ser software independiente sin firma comercial, haz clic en Más información → Ejecutar de todas formas)*.
3. Elige el nombre, la carpeta de destino y marca si deseas accesos directos en el **Escritorio** y/o **Menú Inicio**.
4. Haz clic en **Instalar CF Deployer** y luego en **Abrir CF Deployer**.

#### Opción 2 — Desde el Código Fuente:
1. Clona o descarga este repositorio.
2. Haz **doble clic** en **`instalar.bat`** para abrir el instalador gráfico.

#### Uso diario:
1. En **Inicio**, verifica tu cuenta conectada (o haz clic en **Conectar / Cambiar Cuenta** para iniciar sesión en el navegador).
2. Selecciona **Cloudflare Pages** o **Cloudflare Worker** en el menú lateral.
3. Arrastra tu carpeta/`.zip` (Pages) o script `.js`/`.ts`/`.txt` (Worker), selecciona el destino y haz clic en **Publicar**.

---

### 🔒 Seguridad y Buenas Prácticas

* **Cero Credenciales Expuestas:** No se almacenan tokens ni claves API en el código; toda autenticación utiliza el token OAuth gestionado localmente por Wrangler.
* **Protección de Secrets:** La carga del Worker envía `keep_bindings: ['secret_text', 'secret_key']` y filtra secretos de solo escritura para evitar errores de API y conservar todos los secretos en producción.
* **Limpieza Automática:** Los archivos temporales de extracción `.zip` se eliminan automáticamente al finalizar.

---

### 📄 License / Licença / Licencia

This project is licensed under the [MIT License](LICENSE) — free for personal, educational, and commercial use.
