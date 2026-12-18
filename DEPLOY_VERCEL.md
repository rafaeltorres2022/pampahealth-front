# Deploy do front (Flutter Web) no Vercel

Este guia usa o caminho que você escolheu: **build local + deploy pela CLI do Vercel**.
O Vercel não tem Flutter instalado, então você gera o site na sua máquina e o Vercel apenas hospeda os arquivos prontos.

> Faça antes o deploy da API (`DEPLOY_PYTHONANYWHERE.md`). Você precisa da URL dela: `https://SEUUSUARIO.pythonanywhere.com/api/v1`.

## O que mudou no front

- **Tela de login por e-mail e senha** (`lib/login_page.dart`) e controle de sessão (`lib/auth.dart`). Os usuários ficam no **Supabase Auth** e são criados no painel do Supabase (veja `CONFIGURAR_SUPABASE_AUTH.md` no projeto da API).
- Todas as chamadas à API enviam `Authorization: Bearer <token>` (`lib/api.dart`).
- O token dura cerca de 1 hora. Quando vence, o app **renova sozinho** com o *refresh token* e repete a chamada. Só volta ao login se a sessão tiver acabado de vez.
- Botão **Sair** no cabeçalho (`lib/home_page.dart`).
- Nova dependência: `shared_preferences` (guarda a sessão no navegador).
- O Vercel **não precisa de nenhuma configuração especial**: nenhum `vercel.json`, nenhuma função serverless.

## Sobre a segurança da sessão

- Cada pessoa tem **e-mail e senha próprios**, validados pelo Supabase. A senha nunca fica guardada no front nem na API.
- O token e o refresh token ficam no `localStorage` do navegador. Isso é o padrão em apps web, mas significa que quem usar um computador compartilhado deve clicar em **Sair**.
- Use sempre HTTPS (o Vercel e o PythonAnywhere já usam).
- Para tirar o acesso de alguém: **Ban user** ou **Delete user** no painel do Supabase (o acesso some em até cerca de 1 hora).

## Pré-requisitos (instale uma vez)

1. **Flutter SDK** (canal stable): <https://docs.flutter.dev/get-started/install>. Confira com `flutter doctor`.
2. **Node.js 18 ou superior**: <https://nodejs.org>.
3. **CLI do Vercel**:
   ```bash
   npm install -g vercel
   vercel login
   ```
   O `vercel login` abre o navegador para você entrar na sua conta (crie uma conta gratuita "Hobby" em <https://vercel.com/signup> se ainda não tiver).

## 1. Preparar o projeto Flutter (uma vez)

Faça commit ou backup antes. Na pasta do projeto (onde está o `pubspec.yaml`):

```bash
flutter create . --platforms=web
flutter pub get
```

- `flutter create .` gera a pasta `web/` e não substitui o seu `lib/` nem o `pubspec.yaml`. Confira com `git status`/`git diff`.
- Se o comando criar `test/widget_test.dart` referenciando `MyApp`, apague esse arquivo (ele não faz parte do app).
- A pasta `assets/geo/` precisa existir (o `pubspec.yaml` a declara; sem ela o build falha). Se você já tem os arquivos `.geojson`, mantenha-os lá; se não, o app usa contornos aproximados.

## 2. Testar localmente (recomendado)

Com a API local rodando (`python manage.py runserver`, em modo `development`, que aceita qualquer origem) e um usuário criado no Supabase Auth (painel → Authentication → Users → Add user, com **Auto Confirm User**):

```bash
flutter run -d chrome --dart-define=API_BASE=http://localhost:8000/api/v1
```

Deve aparecer a tela de login; ao entrar, o mapa carrega.

> Não aponte o `flutter run` local para a API de produção: ela só aceita a origem do Vercel (CORS) e o navegador vai bloquear.

## 3. Vincular o projeto ao Vercel (uma vez)

O script de deploy publica a partir de uma pasta `deploy/`, separada do `build/`, para que o vínculo com o Vercel não se perca a cada build.

```bash
mkdir deploy
cd deploy
vercel link
```

Responda às perguntas:

| Pergunta | Resposta |
|---|---|
| Set up "…/deploy"? | `Y` |
| Which scope? | sua conta pessoal |
| Link to existing project? | `N` |
| What's your project's name? | por exemplo `vigiapampa` (isso define a URL `vigiapampa.vercel.app`) |
| In which directory is your code located? | `./` (Enter) |

Se o CLI perguntar sobre configurações de build, não altere nada: não há build no Vercel, apenas arquivos estáticos.
Depois volte para a pasta do projeto: `cd ..`.

## 4. Gerar o build e publicar

A URL da API é gravada no app **durante o build** (`--dart-define`). Ela precisa começar com `https://`, terminar em `/api/v1` e não ter barra no final.

**Linux / macOS / Git Bash:**

```bash
export API_BASE=https://SEUUSUARIO.pythonanywhere.com/api/v1
./deploy_vercel.sh
```

**Windows (PowerShell):**

```powershell
.\deploy_vercel.ps1 -ApiBase https://SEUUSUARIO.pythonanywhere.com/api/v1
```

Se o PowerShell bloquear o script: `Set-ExecutionPolicy -Scope Process Bypass` e rode de novo.

O que o script faz: `flutter pub get` → `flutter build web --release --dart-define=API_BASE=...` → copia `build/web` para `deploy/` → `vercel deploy --prod`.

Ao final, o CLI mostra a URL de produção (algo como `https://vigiapampa.vercel.app`).

**Manualmente, sem o script:**

```bash
flutter build web --release --dart-define=API_BASE=https://SEUUSUARIO.pythonanywhere.com/api/v1
# esvazie deploy/ mantendo a pasta .vercel, copie o conteúdo de build/web para dentro dela, e:
cd deploy
vercel deploy --prod
```

## 5. Liberar o front na API (CORS)

A API só aceita requisições do endereço que você informar. No PythonAnywhere, edite o `.env` da API:

```ini
CORS_ALLOWED_ORIGINS=https://vigiapampa.vercel.app
```

(sem barra no final, com `https://`) e clique em **Reload** na aba **Web**.

Use a URL **de produção do projeto** (a que termina em `.vercel.app` sem hash). As URLs únicas de cada deploy (`vigiapampa-abc123-usuario.vercel.app`) não estão liberadas e não devem ser usadas. Para ver o endereço de produção: painel do Vercel → seu projeto → **Settings → Domains**.

## 6. Verificar

1. Abra a URL de produção. Deve aparecer a tela de login.
2. Entre com o e-mail e a senha de um usuário criado no Supabase Auth.
3. Confira se o mapa, as estatísticas e os filtros carregam.
4. Clique em **Sair** e confirme que volta ao login.

## 7. Publicar uma nova versão

Repita o passo 4. O endereço continua o mesmo.
Se o navegador mostrar a versão antiga, force a atualização com `Ctrl+Shift+R` (o Flutter usa *service worker*, que faz cache dos arquivos).
Ao mudar de API (outra URL), é preciso refazer o build, porque a URL fica gravada no app.

## Domínio próprio (opcional)

Painel do Vercel → projeto → **Settings → Domains → Add**, e siga as instruções de DNS. Depois adicione o novo domínio ao `CORS_ALLOWED_ORIGINS` da API (separado por vírgula) e faça Reload.

## Problemas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| `Error: unable to find directory entry in pubspec.yaml: assets/geo/` | Pasta `assets/geo/` não existe | Crie a pasta (ela já vem com um `.gitkeep`). |
| `flutter build web` diz que o projeto não tem suporte web | Falta a pasta `web/` | Rode `flutter create . --platforms=web`. |
| Tela de login do **Vercel** aparece em vez do app | *Deployment Protection* ativa | Projeto → **Settings → Deployment Protection**: desative a proteção para Production. |
| Login mostra "E-mail ou senha inválidos" com dados certos | Usuário não confirmado ou banido no Supabase | Veja `CONFIGURAR_SUPABASE_AUTH.md` (criar com **Auto Confirm User**). |
| Login mostra "Não foi possível conectar ao servidor" | CORS não liberado, API fora do ar ou `API_BASE` errado | Abra o DevTools (F12 → Console/Network). Se for CORS, ajuste `CORS_ALLOWED_ORIGINS` na API e faça Reload. Se a URL da API estiver errada, refaça o build. |
| Bloqueio de "Mixed Content" | `API_BASE` com `http://` | Use `https://`. O script já recusa `http://`. |
| Volta ao login o tempo todo | Sessão encerrada (usuário banido/apagado ou refresh token revogado) | Entre de novo. Se persistir, veja o error log da API. |
| "Muitas tentativas" no login | Limite de tentativas por IP | Aguarde 1 minuto. |
| `vercel: command not found` | CLI não instalada/PATH | `npm install -g vercel` e abra um novo terminal. |
| Script diz "Projeto Vercel ainda não vinculado" | Falta o passo 3 | `mkdir deploy && cd deploy && vercel link`. |
| Página em branco | Erro no build ou na carga do app | F12 → Console; confira se o deploy incluiu `index.html` e `main.dart.js` (pasta `deploy/`). |
