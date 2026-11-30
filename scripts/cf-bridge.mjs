import fs from 'fs';
import path from 'path';
import os from 'os';
import { execSync, spawn } from 'child_process';

const [, , command, ...args] = process.argv;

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

async function handleDeployPages(targetPath, projectName, accountId) {
  if (!targetPath || !projectName || !accountId) {
    console.error('Parâmetros inválidos para deploy do Pages.');
    process.exit(1);
  }

  let deployDir = targetPath;
  const tempUnzip = path.join(os.tmpdir(), 'cf_deploy_unzipped');
  let usedTemp = false;

  if (fs.statSync(targetPath).isFile()) {
    if (path.extname(targetPath).toLowerCase() !== '.zip') {
      console.error('Para Pages, selecione uma PASTA ou um arquivo .ZIP.');
      process.exit(1);
    }
    console.log('📦 Extraindo arquivo .ZIP temporariamente...');
    if (fs.existsSync(tempUnzip)) fs.rmSync(tempUnzip, { recursive: true, force: true });
    fs.mkdirSync(tempUnzip, { recursive: true });

    const escapedSrc = targetPath.replace(/'/g, "''");
    const escapedDst = tempUnzip.replace(/'/g, "''");
    execSync(
      `powershell.exe -NoProfile -Command "Expand-Archive -LiteralPath '${escapedSrc}' -DestinationPath '${escapedDst}' -Force"`,
      { windowsHide: true, stdio: 'inherit' }
    );

    const entries = fs.readdirSync(tempUnzip, { withFileTypes: true });
    if (!fs.existsSync(path.join(tempUnzip, 'index.html')) && entries.length === 1 && entries[0].isDirectory()) {
      const inner = path.join(tempUnzip, entries[0].name);
      if (fs.existsSync(path.join(inner, 'index.html'))) {
        deployDir = inner;
      } else {
        deployDir = tempUnzip;
      }
    } else {
      deployDir = tempUnzip;
    }
    usedTemp = true;
  }

  console.log(`🚀 Publicando "${deployDir}" no projeto Pages "${projectName}"...`);
  const code = await runCommandStreaming(
    'npx.cmd',
    ['--yes', 'wrangler', 'pages', 'deploy', `"${deployDir}"`, `--project-name="${projectName}"`],
    { CLOUDFLARE_ACCOUNT_ID: accountId }
  );

  if (usedTemp && fs.existsSync(tempUnzip)) {
    fs.rmSync(tempUnzip, { recursive: true, force: true });
  }

  console.log('JSON_RESULT:' + JSON.stringify({ success: code === 0, target: projectName, type: 'Pages' }));
  process.exit(code);
}

async function handleDeployWorker(filePath, workerName, accountId) {
  if (!filePath || !workerName || !accountId) {
    console.error('Parâmetros inválidos para deploy do Worker.');
    process.exit(1);
  }

  const token = getToken();
  const ext = path.extname(filePath).toLowerCase();
  if (ext === '.ts') {
    console.log('⚠️ Aviso: arquivo .ts detectado — enviando módulo direto (certifique-se de não haver sintaxe TS incompatível com JS).');
  }

  console.log(`🔒 Lendo bindings existentes do Worker "${workerName}"...`);
  const bRes = await fetch(`https://api.cloudflare.com/client/v4/accounts/${accountId}/workers/scripts/${workerName}/bindings`, {
    headers: { Authorization: `Bearer ${token}` }
  });
  const bData = await bRes.json();
  const existingBindings = (bData.result || []).filter(
    (b) => b.type !== 'secret_text' && !(b.type === 'plain_text' && !b.text)
  );

  let settings = {};
  try {
    const sRes = await fetch(`https://api.cloudflare.com/client/v4/accounts/${accountId}/workers/scripts/${workerName}/settings`, {
      headers: { Authorization: `Bearer ${token}` }
    });
    const sData = await sRes.json();
    if (sData.success && sData.result) settings = sData.result;
  } catch {}

  const bindingNames = existingBindings.map((b) => b.name).join(', ') || 'Nenhum recurso extra';
  console.log(`🔒 Bindings preservados: ${bindingNames} (+ Secrets protegidos via keep_bindings)`);

  const scriptCode = fs.readFileSync(filePath, 'utf8');
  const metadata = {
    main_module: 'worker.js',
    bindings: existingBindings,
    keep_bindings: ['secret_text', 'secret_key'],
    compatibility_date: settings.compatibility_date || '2024-01-01'
  };
  if (Array.isArray(settings.compatibility_flags) && settings.compatibility_flags.length > 0) {
    metadata.compatibility_flags = settings.compatibility_flags;
  }

  const form = new FormData();
  form.append('metadata', JSON.stringify(metadata));
  form.append('worker.js', new Blob([scriptCode], { type: 'application/javascript+module' }), 'worker.js');

  console.log(`🚀 Enviando script para Cloudflare Worker "${workerName}"...`);
  const putRes = await fetch(`https://api.cloudflare.com/client/v4/accounts/${accountId}/workers/scripts/${workerName}`, {
    method: 'PUT',
    headers: { Authorization: `Bearer ${token}` },
    body: form
  });

  console.log(`HTTP Status: ${putRes.status}`);
  const textResp = await putRes.text();
  let success = false;
  try {
    const parsed = JSON.parse(textResp);
    success = Boolean(parsed.success);
    if (!success && parsed.errors?.length) {
      console.error('Erro Cloudflare:', JSON.stringify(parsed.errors));
    }
  } catch {
    console.log(textResp);
  }

  console.log('JSON_RESULT:' + JSON.stringify({ success, target: workerName, type: 'Worker' }));
  process.exit(success ? 0 : 1);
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
      await handleDeployPages(args[0], args[1], args[2]);
    } else if (command === 'deploy-worker') {
      await handleDeployWorker(args[0], args[1], args[2]);
    } else {
      console.error('Comando desconhecido:', command);
      process.exit(1);
    }
  } catch (err) {
    console.error('Erro inesperado:', err.message);
    process.exit(1);
  }
})();