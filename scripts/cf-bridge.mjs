import fs from 'fs';
import path from 'path';
import os from 'os';
import { execSync, spawn } from 'child_process';

const [, , command, ...args] = process.argv;

const CF_API = 'https://api.cloudflare.com/client/v4';

async function cf_api(token, caminho, opcoes = {}) {
  const resposta = await fetch(`${CF_API}${caminho}`, {
    ...opcoes,
    headers: { Authorization: `Bearer ${token}`, ...(opcoes.headers || {}) }
  });
  const texto = await resposta.text();
  let json = null;
  try { json = JSON.parse(texto); } catch {}
  return { status: resposta.status, ok: resposta.ok && Boolean(json?.success), json, texto };
}

function finish_with_error(mensagem, alvo = '', tipo = '') {
  console.error(mensagem);
  console.log('JSON_RESULT:' + JSON.stringify({ success: false, target: alvo, type: tipo, error: mensagem }));
  process.exit(1);
}

async function ler_settings_worker(token, accountId, nome) {
  const r = await cf_api(token, `/accounts/${accountId}/workers/scripts/${encodeURIComponent(nome)}/settings`);
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`Falha ao ler o Worker (HTTP ${r.status}). Deploy cancelado para proteger bindings.`);
  return r.json.result || {};
}

async function pages_existe(token, accountId, nome) {
  const r = await cf_api(token, `/accounts/${accountId}/pages/projects/${encodeURIComponent(nome)}`);
  if (r.status === 404) return false;
  if (!r.ok) throw new Error(`Falha ao verificar o projeto Pages (HTTP ${r.status}).`);
  return true;
}

function preparar_codigo_worker(filePath) {
  if (path.extname(filePath).toLowerCase() !== '.ts') {
    return fs.readFileSync(filePath, 'utf8');
  }
  console.log('🛠️ Compilando TypeScript com esbuild...');
  const saida = path.join(os.tmpdir(), `cf_worker_${Date.now()}.js`);
  try {
    execSync(`npx.cmd --yes esbuild "${filePath}" --format=esm --target=es2022 --outfile="${saida}"`, {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
      windowsHide: true
    });
    return fs.readFileSync(saida, 'utf8');
  } finally {
    if (fs.existsSync(saida)) fs.rmSync(saida, { force: true });
  }
}

function getToken() {
  const raw = execSync('npx.cmd --yes wrangler auth token --json', {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'ignore'],
    windowsHide: true
  });
  const parsed = JSON.parse(raw.slice(raw.indexOf('{'), raw.lastIndexOf('}') + 1));
  return parsed.token;
}

function runCommandStreaming(cmd, cmdArgs, extraEnv = {}) {
  return new Promise((resolve) => {
    const child = spawn(cmd, cmdArgs, {
      shell: true,
      windowsHide: true,
      stdio: ['ignore', 'pipe', 'pipe'],
      env: { ...process.env, ...extraEnv }
    });

    child.stdout.on('data', (chunk) => {
      process.stdout.write(chunk.toString('utf8'));
    });

    child.stderr.on('data', (chunk) => {
      process.stdout.write(chunk.toString('utf8'));
    });

    child.on('close', (code) => resolve(code ?? 1));
    child.on('error', (err) => {
      console.error('Erro ao executar comando:', err.message);
      resolve(1);
    });
  });
}

async function handleStatus() {
  let whoami = null;
  try {
    const raw = execSync('npx.cmd --yes wrangler whoami --json', {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
      windowsHide: true
    });
    whoami = JSON.parse(raw.slice(raw.indexOf('{'), raw.lastIndexOf('}') + 1));
  } catch {
    whoami = null;
  }

  let accounts = [];
  let email = whoami?.email || '';
  let authType = whoami?.authType || '';
  let loggedIn = Boolean(whoami?.loggedIn);

  try {
    const token = getToken();
    const res = await fetch('https://api.cloudflare.com/client/v4/accounts', {
      headers: { Authorization: `Bearer ${token}` }
    });
    const data = await res.json();
    if (data.success && Array.isArray(data.result)) {
      accounts = data.result.map((a) => ({ id: a.id, name: a.name }));
      loggedIn = true;
    }
  } catch {
    if (Array.isArray(whoami?.accounts)) {
      accounts = whoami.accounts.map((a) => ({ id: a.id, name: a.name }));
    }
  }

  if (!loggedIn && accounts.length > 0) loggedIn = true;

  console.log('JSON_RESULT:' + JSON.stringify({
    loggedIn,
    email: email || (loggedIn ? 'Sessão OAuth ativa' : 'Nenhuma conta conectada'),
    authType,
    accounts
  }));
}

async function handleListResources(accountId) {
  if (!accountId) {
    console.log('JSON_RESULT:' + JSON.stringify({ pages: [], workers: [] }));
    return;
  }

  const token = getToken();
  let pages = [];
  let workers = [];

  try {
    const pRes = await fetch(`https://api.cloudflare.com/client/v4/accounts/${accountId}/pages/projects`, {
      headers: { Authorization: `Bearer ${token}` }
    });
    const pData = await pRes.json();
    if (pData.success && Array.isArray(pData.result)) {
      pages = pData.result.map((p) => p.name).filter(Boolean);
    }
  } catch {}

  if (pages.length === 0) {
    try {
      const raw = execSync('npx.cmd --yes wrangler pages project list --json', {
        encoding: 'utf8',
        stdio: ['ignore', 'pipe', 'ignore'],
        windowsHide: true,
        env: { ...process.env, CLOUDFLARE_ACCOUNT_ID: accountId }
      });
      const jsonStr = raw.slice(raw.indexOf('['), raw.lastIndexOf(']') + 1);
      if (jsonStr) {
        pages = JSON.parse(jsonStr).map((p) =>
          typeof p === 'string'
            ? p
            : Array.isArray(p)
              ? p[0]
              : p['Project Name'] || p.name || p.Name || Object.values(p)[0]
        ).filter(Boolean);
      }
    } catch {}
  }

  try {
    const wRes = await fetch(`https://api.cloudflare.com/client/v4/accounts/${accountId}/workers/scripts`, {
      headers: { Authorization: `Bearer ${token}` }
    });
    const wData = await wRes.json();
    if (wData.success && Array.isArray(wData.result)) {
      workers = wData.result.map((w) => w.id).filter(Boolean);
    }
  } catch {}

  console.log('JSON_RESULT:' + JSON.stringify({ pages, workers }));
}

async function handleDeployPages(targetPath, projectName, accountId, modo = 'existente') {
  if (!targetPath || !projectName || !accountId) {
    finish_with_error('Parâmetros inválidos para deploy do Pages.', projectName, 'Pages');
  }

  const token = getToken();
  let existe;
  try {
    existe = await pages_existe(token, accountId, projectName);
  } catch (erro) {
    finish_with_error(erro.message, projectName, 'Pages');
  }
  if (modo === 'novo' && existe) {
    finish_with_error(`Já existe um projeto Pages chamado "${projectName}" nesta conta.`, projectName, 'Pages');
  }
  if (modo !== 'novo' && !existe) {
    finish_with_error(`O projeto Pages "${projectName}" não existe nesta conta.`, projectName, 'Pages');
  }
  if (modo === 'novo') {
    console.log(`🆕 Criando projeto Pages "${projectName}"...`);
    const criacao = await cf_api(token, `/accounts/${accountId}/pages/projects`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ name: projectName, production_branch: 'main' })
    });
    if (!criacao.ok) {
      const motivo = criacao.json?.errors ? JSON.stringify(criacao.json.errors) : criacao.texto;
      finish_with_error(`Não foi possível criar o projeto Pages: ${motivo}`, projectName, 'Pages');
    }
    console.log('✅ Projeto criado.');
  }

  let deployDir = targetPath;
  const tempUnzip = path.join(os.tmpdir(), 'cf_deploy_unzipped');
  let usedTemp = false;
  let code = 1;

  try {
    if (fs.statSync(targetPath).isFile()) {
      if (path.extname(targetPath).toLowerCase() !== '.zip') {
        finish_with_error('Para Pages, selecione uma PASTA ou um arquivo .ZIP.', projectName, 'Pages');
      }
      console.log('📦 Extraindo arquivo .ZIP temporariamente...');
      if (fs.existsSync(tempUnzip)) fs.rmSync(tempUnzip, { recursive: true, force: true });
      fs.mkdirSync(tempUnzip, { recursive: true });
      usedTemp = true;

      const escapedSrc = targetPath.replace(/'/g, "''");
      const escapedDst = tempUnzip.replace(/'/g, "''");
      execSync(
        `powershell.exe -NoProfile -Command "Expand-Archive -LiteralPath '${escapedSrc}' -DestinationPath '${escapedDst}' -Force"`,
        { windowsHide: true, stdio: 'inherit' }
      );

      const entries = fs.readdirSync(tempUnzip, { withFileTypes: true });
      if (!fs.existsSync(path.join(tempUnzip, 'index.html')) && entries.length === 1 && entries[0].isDirectory()) {
        const inner = path.join(tempUnzip, entries[0].name);
        deployDir = fs.existsSync(path.join(inner, 'index.html')) ? inner : tempUnzip;
      } else {
        deployDir = tempUnzip;
      }
    }

    console.log(`🚀 Publicando "${deployDir}" no projeto Pages "${projectName}"...`);
    code = await runCommandStreaming(
      'npx.cmd',
      ['--yes', 'wrangler', 'pages', 'deploy', `"${deployDir}"`, `--project-name="${projectName}"`],
      { CLOUDFLARE_ACCOUNT_ID: accountId }
    );
  } finally {
    if (usedTemp && fs.existsSync(tempUnzip)) {
      fs.rmSync(tempUnzip, { recursive: true, force: true });
    }
  }

  console.log('JSON_RESULT:' + JSON.stringify({ success: code === 0, target: projectName, type: 'Pages' }));
  process.exit(code);
}

async function handleDeployWorker(filePath, workerName, accountId, modo = 'existente') {
  if (!filePath || !workerName || !accountId) {
    finish_with_error('Parâmetros inválidos para deploy do Worker.', workerName, 'Worker');
  }

  const token = getToken();
  let settingsAtuais;
  try {
    settingsAtuais = await ler_settings_worker(token, accountId, workerName);
  } catch (erro) {
    finish_with_error(erro.message, workerName, 'Worker');
  }
  const existe = settingsAtuais !== null;

  if (modo === 'novo' && existe) {
    finish_with_error(`Já existe um Worker chamado "${workerName}" nesta conta. Use o modo existente para atualizá-lo.`, workerName, 'Worker');
  }
  if (modo !== 'novo' && !existe) {
    finish_with_error(`O Worker "${workerName}" não foi encontrado nesta conta.`, workerName, 'Worker');
  }

  let scriptCode;
  try {
    scriptCode = preparar_codigo_worker(filePath);
  } catch (erro) {
    finish_with_error(`Falha ao compilar o script: ${String(erro.stderr || erro.message)}`, workerName, 'Worker');
  }

  let bindingsPreservados = [];
  let compatibilityDate = new Date().toISOString().slice(0, 10);
  let compatibilityFlags = [];

  if (existe) {
    bindingsPreservados = (settingsAtuais.bindings || []).filter((b) => b.type !== 'secret_text');
    if (settingsAtuais.compatibility_date) compatibilityDate = settingsAtuais.compatibility_date;
    if (Array.isArray(settingsAtuais.compatibility_flags)) compatibilityFlags = settingsAtuais.compatibility_flags;
    const resumo = bindingsPreservados.map((b) => `${b.name} (${b.type})`).join(', ') || 'nenhum';
    console.log(`🔒 Bindings que serão mantidos: ${resumo}`);
  }
  console.log('🔒 Secrets serão mantidos pela Cloudflare (keep_bindings).');

  const metadata = {
    main_module: 'worker.js',
    bindings: bindingsPreservados,
    keep_bindings: ['secret_text', 'secret_key'],
    compatibility_date: compatibilityDate
  };
  if (compatibilityFlags.length > 0) {
    metadata.compatibility_flags = compatibilityFlags;
  }

  const form = new FormData();
  form.append('metadata', JSON.stringify(metadata));
  form.append('worker.js', new Blob([scriptCode], { type: 'application/javascript+module' }), 'worker.js');

  console.log(`🚀 Enviando script para o Worker "${workerName}"...`);
  const putRes = await cf_api(token, `/accounts/${accountId}/workers/scripts/${encodeURIComponent(workerName)}`, {
    method: 'PUT',
    body: form
  });

  console.log(`HTTP Status: ${putRes.status}`);
  if (!putRes.ok) {
    const motivo = putRes.json?.errors ? JSON.stringify(putRes.json.errors) : putRes.texto;
    finish_with_error(`Erro Cloudflare: ${motivo}`, workerName, 'Worker');
  }

  console.log('JSON_RESULT:' + JSON.stringify({ success: true, target: workerName, type: 'Worker' }));
  process.exit(0);
}

(async () => {
  try {
    if (command === 'status') {
      await handleStatus();
    } else if (command === 'list') {
      await handleListResources(args[0]);
    } else if (command === 'login') {
      console.log('🌐 Abrindo autenticação da Cloudflare no navegador...');
      const code = await runCommandStreaming('npx.cmd', ['--yes', 'wrangler', 'login']);
      process.exit(code);
    } else if (command === 'logout') {
      console.log('🚪 Desconectando sessão atual da Cloudflare...');
      const code = await runCommandStreaming('npx.cmd', ['--yes', 'wrangler', 'logout']);
      process.exit(code);
    } else if (command === 'deploy-pages') {
      await handleDeployPages(args[0], args[1], args[2], args[3]);
    } else if (command === 'deploy-worker') {
      await handleDeployWorker(args[0], args[1], args[2], args[3]);
    } else {
      console.error('Comando desconhecido:', command);
      process.exit(1);
    }
  } catch (err) {
    console.error('Erro inesperado:', err.message);
    process.exit(1);
  }
})();