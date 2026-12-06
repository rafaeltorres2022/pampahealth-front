#!/usr/bin/env python3
"""
Gera assets/geo/{pampa,paises,divisoes}.geojson para o app VigiaPampa.

Fontes (confira licença/atribuição de cada uma):
  - Limites administrativos: geoBoundaries (gbOpen)  https://www.geoboundaries.org
      Brasil ADM2 = municípios | Argentina ADM2 = departamentos/partidos | Uruguai ADM1 = departamentos
  - Área do bioma (opcional): Resolve Ecoregions 2017 (Ecoregions2017.zip)

Instalação:  pip install geopandas shapely
Uso:
  python tools/preparar_geo.py --ecorregioes Ecoregions2017.zip --listar
  python tools/preparar_geo.py --ecorregioes Ecoregions2017.zip --nomes "Humid Pampas,Uruguayan savanna"
  python tools/preparar_geo.py            # sem ecorregiões: recorta por --bbox
Se a API do geoBoundaries mudar, baixe os GeoJSON manualmente e use --bra/--arg/--ury.
"""

import argparse, json, os, ssl, sys, tempfile, urllib.request
import geopandas as gpd
from shapely.geometry import box
from shapely.ops import unary_union

UA = {"User-Agent": "vigiapampa-geo/1.0"}
CTX = ssl.create_default_context()


def contexto(verificar=True):
    """Usa os certificados do pacote 'certifi' (pip install --upgrade certifi) quando disponível."""
    if not verificar:
        c = ssl.create_default_context()
        c.check_hostname = False
        c.verify_mode = ssl.CERT_NONE
        return c
    try:
        import certifi

        return ssl.create_default_context(cafile=certifi.where())
    except ImportError:
        return ssl.create_default_context()


NIVEIS = [
    ("BRA", "ADM2", "Brasil"),
    ("ARG", "ADM2", "Argentina"),
    ("URY", "ADM1", "Uruguai"),
]


def baixar(url, destino):
    with (
        urllib.request.urlopen(
            urllib.request.Request(url, headers=UA), timeout=180, context=CTX
        ) as r,
        open(destino, "wb") as f,
    ):
        f.write(r.read())
    return destino


def geoboundaries(iso, nivel, tmp, arquivo=None):
    if arquivo:
        return gpd.read_file(arquivo)
    meta_url = f"https://www.geoboundaries.org/api/current/gbOpen/{iso}/{nivel}/"
    meta = json.load(
        urllib.request.urlopen(
            urllib.request.Request(meta_url, headers=UA), timeout=60, context=CTX
        )
    )
    if isinstance(meta, list):
        meta = meta[0]
    url = meta.get("simplifiedGeometryGeoJSON") or meta["gjDownloadURL"]
    print(f"  baixando {iso} {nivel}: {url}")
    return gpd.read_file(baixar(url, os.path.join(tmp, f"{iso}_{nivel}.geojson")))


def area_pampa(args):
    if not args.ecorregioes:
        print("Sem --ecorregioes: usando o retângulo --bbox como área do mapa.")
        return box(*args.bbox)
    caminho = args.ecorregioes
    if caminho.lower().endswith(".zip") and not caminho.startswith("zip://"):
        caminho = "zip://" + caminho
    eco = gpd.read_file(caminho, bbox=tuple(args.bbox)).to_crs(4326)
    if args.listar:
        print("Ecorregiões na região:")
        for n in sorted(eco["ECO_NAME"].unique()):
            print("  -", n)
        sys.exit(0)
    nomes = [n.strip() for n in args.nomes.split(",")]
    sel = eco[eco["ECO_NAME"].isin(nomes)]
    if sel.empty:
        sys.exit(
            f"Nenhuma ecorregião encontrada com {nomes}. Use --listar para ver os nomes."
        )
    return unary_union(sel.geometry).simplify(args.tol, preserve_topology=True)


def salvar(gdf, caminho):
    try:
        gdf.to_file(caminho, driver="GeoJSON", COORDINATE_PRECISION=4)
    except Exception:
        gdf.to_file(caminho, driver="GeoJSON")
    print(f"  {caminho}  ({os.path.getsize(caminho) / 1024:.0f} KB)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ecorregioes")
    ap.add_argument("--nomes", default="Humid Pampas,Uruguayan savanna")
    ap.add_argument("--listar", action="store_true")
    ap.add_argument(
        "--bbox",
        type=lambda s: [float(x) for x in s.split(",")],
        default="-66,-42,-47,-27",
    )
    ap.add_argument(
        "--tol", type=float, default=0.01, help="simplificação em graus (~1 km)"
    )
    ap.add_argument("--saida", default="assets/geo")
    ap.add_argument("--bra")
    ap.add_argument("--arg")
    ap.add_argument("--ury")
    ap.add_argument(
        "--sem-verificar-ssl",
        action="store_true",
        help="ÚLTIMO RECURSO: não valida o certificado HTTPS (dados públicos, sem login)",
    )
    args = ap.parse_args()
    global CTX
    CTX = contexto(not args.sem_verificar_ssl)
    if isinstance(args.bbox, str):
        args.bbox = [float(x) for x in args.bbox.split(",")]

    os.makedirs(args.saida, exist_ok=True)
    area = area_pampa(args)
    locais = {"BRA": args.bra, "ARG": args.arg, "URY": args.ury}
    paises, divisoes = [], []
    with tempfile.TemporaryDirectory() as tmp:
        for iso, nivel, nome in NIVEIS:
            try:
                gdf = geoboundaries(iso, nivel, tmp, locais[iso]).to_crs(4326)
            except Exception as e:
                sys.exit(
                    f"Falha ao baixar {iso} {nivel}: {e}\n"
                    "Baixe o GeoJSON manualmente e use --bra / --arg / --ury (veja o cabeçalho do script)."
                )
            gdf = gdf[gdf.intersects(area)].copy()
            gdf["geometry"] = gdf.geometry.simplify(
                args.tol, preserve_topology=True
            ).buffer(0)
            col = "shapeName" if "shapeName" in gdf.columns else gdf.columns[0]
            gdf["nome"] = gdf[col]
            gdf["pais"] = iso
            divisoes.append(gdf[["nome", "pais", "geometry"]])
            paises.append(
                gpd.GeoDataFrame(
                    {"nome": [nome], "pais": [iso]},
                    geometry=[unary_union(gdf.geometry)],
                    crs=4326,
                )
            )
    print("Gravando:")
    salvar(
        gpd.GeoDataFrame({"nome": ["Pampa"], "pais": [""]}, geometry=[area], crs=4326),
        os.path.join(args.saida, "pampa.geojson"),
    )
    salvar(
        gpd.GeoDataFrame(gpd.pd.concat(paises, ignore_index=True), crs=4326),
        os.path.join(args.saida, "paises.geojson"),
    )
    salvar(
        gpd.GeoDataFrame(gpd.pd.concat(divisoes, ignore_index=True), crs=4326),
        os.path.join(args.saida, "divisoes.geojson"),
    )
    print("Pronto. Rode 'flutter clean' e 'flutter run' de novo.")


if __name__ == "__main__":
    main()
