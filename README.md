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
