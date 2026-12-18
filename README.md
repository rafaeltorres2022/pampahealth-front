# VigiaPampa (Flutter Web)

Front-end do monitoramento de zoonoses no bioma Pampa. Consome a `zoonoses_api`
(Django) e exige **login por e-mail e senha**: a API valida no Supabase Auth e devolve um token,
que o app envia em todas as chamadas (`Authorization: Bearer <token>`) e renova sozinho.

Os usuários são criados pelo administrador no painel do Supabase (Authentication → Users);
veja `CONFIGURAR_SUPABASE_AUTH.md` no projeto da API.

## Primeira configuração

    flutter create . --platforms=web   # gera a pasta web/ (mantém lib/ e pubspec.yaml); faça commit/backup antes
    flutter pub get

> `assets/geo/` precisa existir (o `pubspec.yaml` a declara). Se você já tem os
> arquivos `.geojson` do mapa (veja `tools/preparar_geo.py` e `assets/geo/LEIAME.txt`),
> mantenha-os ali. Sem eles o app usa contornos aproximados.

## Rodar localmente

Com a API local rodando (`python manage.py runserver`) e um usuário criado no Supabase Auth:

    flutter run -d chrome --dart-define=API_BASE=http://localhost:8000/api/v1

## Publicar no Vercel

Veja **DEPLOY_VERCEL.md**.
