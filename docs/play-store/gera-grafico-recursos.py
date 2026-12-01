"""Gera o grafico de recursos da Play (1024 x 500, PNG sem transparencia).

Usa o logo da loja, a fonte Montserrat do app e duas capturas de
docs/play-store/capturas/. Para regerar depois de trocar as capturas:

    python3 -m venv /tmp/venv-graficos
    /tmp/venv-graficos/bin/pip install pillow==11.3.0
    /tmp/venv-graficos/bin/python docs/play-store/gera-grafico-recursos.py

Saida: docs/play-store/grafico-recursos.png
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAIZ = Path(__file__).resolve().parents[2]
FONTES = RAIZ / "app/src/main/res/font"
CAPTURAS = RAIZ / "docs/play-store/capturas"
LOGO = RAIZ / "app/src/main/ic_autocare_logo-playstore.png"
SAIDA = RAIZ / "docs/play-store/grafico-recursos.png"

LARGURA, ALTURA = 1024, 500
# Paleta do app (ui/theme/Color.kt).
PETROLEO = (15, 59, 71)  # PetroleoClaro
PETROLEO_CONTAINER_ESCURO = (27, 90, 107)  # PetroleoContainerEscuro
PETROLEO_CONTAINER_CLARO = (191, 224, 232)  # PetroleoContainerClaro
AMBAR = (232, 163, 61)  # AmbarClaro
TINTA = (11, 26, 31)  # TintaClara
BRANCO = (255, 255, 255)


def fonte(peso: str, tamanho: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTES / f"montserrat_{peso}.ttf"), tamanho)


def fundo() -> Image.Image:
    """Degrade diagonal do petroleo do app para o container escuro."""
    base = Image.new("RGB", (LARGURA, ALTURA), PETROLEO)
    destino = Image.new("RGB", (LARGURA, ALTURA), PETROLEO_CONTAINER_ESCURO)
    # Mistura de um degrade horizontal com um vertical: girar um degrade so
    # deixava uma quina visivel no meio da arte.
    vertical = Image.linear_gradient("L").resize((LARGURA, ALTURA))
    horizontal = Image.linear_gradient("L").rotate(90).transpose(Image.FLIP_LEFT_RIGHT).resize((LARGURA, ALTURA))
    mascara = Image.blend(horizontal, vertical, 0.35)
    return Image.composite(destino, base, mascara)


def cartao_logo(lado: int) -> Image.Image:
    """Logo sobre um cartao branco arredondado: o logo tem fundo branco."""
    cartao = Image.new("RGBA", (lado, lado), (0, 0, 0, 0))
    ImageDraw.Draw(cartao).rounded_rectangle((0, 0, lado - 1, lado - 1), radius=lado // 5, fill=BRANCO)
    logo = Image.open(LOGO).convert("RGBA").resize((lado - 12, lado - 12), Image.LANCZOS)
    cartao.alpha_composite(logo, (6, 6))
    return cartao


def celular(captura: Path, largura: int) -> Image.Image:
    """Captura com cantos arredondados dentro de uma moldura fina escura."""
    tela = Image.open(captura).convert("RGB")
    altura = round(tela.height * largura / tela.width)
    tela = tela.resize((largura, altura), Image.LANCZOS)
    borda, raio = 7, 30
    quadro = Image.new("RGBA", (largura + 2 * borda, altura + 2 * borda), (0, 0, 0, 0))
    ImageDraw.Draw(quadro).rounded_rectangle(
        (0, 0, quadro.width - 1, quadro.height - 1), radius=raio + borda, fill=TINTA
    )
    mascara = Image.new("L", tela.size, 0)
    ImageDraw.Draw(mascara).rounded_rectangle((0, 0, largura - 1, altura - 1), radius=raio, fill=255)
    quadro.paste(tela, (borda, borda), mascara)
    return quadro


def com_sombra(img: Image.Image, destino: Image.Image, pos: tuple[int, int]) -> None:
    sombra = Image.new("RGBA", destino.size, (0, 0, 0, 0))
    silhueta = Image.new("RGBA", img.size, (0, 0, 0, 110))
    sombra.paste(silhueta, (pos[0] + 10, pos[1] + 14), img)
    destino.alpha_composite(sombra.filter(ImageFilter.GaussianBlur(14)))
    destino.alpha_composite(img, pos)


def main() -> None:
    arte = fundo().convert("RGBA")
    desenho = ImageDraw.Draw(arte)

    # Coluna de texto, a esquerda. A Play pode cortar as bordas em alguns
    # formatos, entao nada importante fica a menos de ~50 px delas.
    x = 64
    arte.alpha_composite(cartao_logo(124), (x, 58))

    titulo = fonte("bold", 44)
    for i, linha in enumerate(("Manutenção do carro", "sempre em dia")):
        desenho.text((x, 212 + i * 54), linha, font=titulo, fill=BRANCO)
    desenho.rounded_rectangle((x, 336, x + 64, 342), radius=3, fill=AMBAR)

    apoio = fonte("medium", 21)
    for i, linha in enumerate(("Lembretes por quilometragem e por data.", "Sem cadastro: seus dados ficam no aparelho.")):
        desenho.text((x, 364 + i * 32), linha, font=apoio, fill=PETROLEO_CONTAINER_CLARO)

    # Dois celulares a direita, o de tras um pouco mais alto. Saem pela borda
    # de baixo de proposito: a parte de cima das telas e a que diz o que o app faz.
    com_sombra(celular(CAPTURAS / "2-detalhe.png", 196), arte, (802, 40))
    com_sombra(celular(CAPTURAS / "1-inicio.png", 206), arte, (660, 84))

    arte.convert("RGB").save(SAIDA, optimize=True)
    print(f"{SAIDA.relative_to(RAIZ)}: {arte.width} x {arte.height}")


if __name__ == "__main__":
    main()
