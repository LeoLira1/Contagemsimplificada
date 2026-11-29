/// Endereçamento físico da loja — rótulos de gôndola, estante, expositor e
/// palete.
///
/// Este arquivo é um PORTE do esquema de endereços do app Gôndolas
/// (`leolira1/Gondolas`, `lib/models.dart`). O app de contagem só precisa
/// LER endereços e escrevê-los na tela; toda a parte de geometria 3D, cores
/// e desenho ficou de fora. As constantes e a lógica de rotulagem, porém,
/// precisam bater EXATAMENTE com as do Gôndolas — os dois leem as mesmas
/// linhas de `estoque_localizado` / `estante_layout` / `gondola_layout`, e
/// uma divergência aqui mandaria o conferente para a prateleira errada.
///
/// Ao mexer em qualquer constante deste arquivo, confira o original antes.
library;

import 'dart:math' as math;

// ─────────────────────────────────────────────────────────────────────────────
// Gôndolas
// ─────────────────────────────────────────────────────────────────────────────

/// Face 1-6 da gôndola derivada da posição (px, pz) da caixa na prateleira.
/// Face 1 = voltada para a entrada (+Z), numeração horária vista de cima.
/// A face não é persistida no Turso — é sempre derivada de pos_x/pos_z.
int faceFromPos(double px, double pz) {
  final ang = math.atan2(pz, px) * 180 / math.pi; // graus
  var k = (((90 - ang) / 60).round()) % 6;
  if (k < 0) k += 6;
  return k + 1;
}

/// Nome dos três andares de uma gôndola, de baixo para cima.
const List<String> andarNomes = ['Base', 'Meio', 'Topo'];

// ─────────────────────────────────────────────────────────────────────────────
// Estantes, expositores e paletes
// ─────────────────────────────────────────────────────────────────────────────

const int numColunasEstante = 3;
const int niveisProdutoPadrao = 4;
const int niveisProdutoEstendido = 5;
const Set<int> estantesComLabelEstendido = {3, 4};

// Estante 8: EDR-300 de aço, coluna única, 6 prateleiras.
const int estanteEdr300Num = 8;
const int niveisProdutoEdr300 = 6;

// Estante 6: 3 EDR-300 lado a lado — uma estante só, 3 módulos.
const int estanteEdr300TriplaNum = 6;
const int colunasEdr300Tripla = 3;

bool ehEstanteEdr300(int estanteNum) =>
    estanteNum == estanteEdr300Num || estanteNum == estanteEdr300TriplaNum;

// Expositor MagnoJet: painel canaletado com ganchos.
const int expositorMagnojetNum = 9;
const int colunasExpositorMagnojet = 4;
const int linhasExpositorMagnojet = 6;
const int colunasIntercaladasMagnojet = colunasExpositorMagnojet - 1; // 3
const int colunasTotalMagnojet =
    colunasExpositorMagnojet + colunasIntercaladasMagnojet; // 7
const int nivelBaseMagnojet = linhasExpositorMagnojet;
const int colunasBaseMagnojet = 5;

// Expositor Nellore Isoflex/Avant: painel slatwall.
const int expositorNelloreNum = 19;
const int colunasExpositorNellore = 5;
const int niveisExpositorNellore = 6;

/// Colunas de cada nível do Expositor Nellore: base e cestos têm 4,
/// ganchos e prateleiras têm 5.
int colunasNivelNellore(int nivel) => (nivel == 0 || nivel == 3) ? 4 : 5;

// Expositor Monitor Produtos Agropecuários: escalonado, 4 níveis × 5 colunas.
const int expositorMonitorNum = 20;
const int colunasExpositorMonitor = 5;
const int niveisExpositorMonitor = 4;

// Expositor de Madeira: escada de 3 degraus × 6 produtos encostada no Balcão
// de Atendimento. Letras contínuas de cima pra baixo, sem caso especial:
// A–F no degrau de cima, G–L no do meio, M–R no de baixo — igual à etiqueta
// (Gôndolas, lib/models.dart). Sem estas constantes ele caía na estante
// padrão (4 níveis × 3 colunas) e o degrau de baixo saía J–O em vez de M–R.
const int expositorMadeiraNum = 24;
const int colunasExpositorMadeira = 6;
const int niveisExpositorMadeira = 3;

// Ilha de paletes (22) e mostruário de ferragens (23): só o Gêmeo (cópia web
// do Gôndolas) os desenha. Ilha: nível = espaço 0–11, coluna = produto 0–4.
// Mostruário: nível = posição 0–19. Mesmos rótulos do MCP CAMDA Estoque.
const int ilhaNum = 22;
const int mostruarioNum = 23;

// Estante Parede: peça única dividida em 6 seções (13 a 18).
const int estanteParedeMin = 13;
const int estanteParedeMax = 18;
const int niveisProdutoParede = 6;
const int colunasParede = 2;

bool ehEstanteParede(int estanteNum) =>
    estanteNum >= estanteParedeMin && estanteNum <= estanteParedeMax;

// Paletes de madeira do piso — números a partir de 101, nunca reciclados.
const int paleteNumMin = 101;
const int colunasPalete = 5;
const int fileirasPalete = 3;

bool ehPalete(int estanteNum) => estanteNum >= paleteNumMin;

/// Estantes que saíram da loja (substituídas pela Estante Parede). As linhas
/// antigas continuam no Turso, mas o produto deve ser recadastrado na parede —
/// mandar o conferente até elas seria mandá-lo a um lugar que não existe mais.
const Set<int> estantesRemovidas = {3, 4};

bool temNivelTopoPara(int estanteNum) =>
    estantesComLabelEstendido.contains(estanteNum);

int niveisProdutoPara(int estanteNum) {
  if (ehPalete(estanteNum)) return fileirasPalete;
  return ehEstanteEdr300(estanteNum)
      ? niveisProdutoEdr300
      : estanteNum == expositorMagnojetNum
          ? linhasExpositorMagnojet + 1 // ganchos (0–5) + base (6)
          : estanteNum == expositorNelloreNum
              ? niveisExpositorNellore
              : estanteNum == expositorMonitorNum
                  ? niveisExpositorMonitor
                  : estanteNum == expositorMadeiraNum
                      ? niveisExpositorMadeira
                      : ehEstanteParede(estanteNum)
                      ? niveisProdutoParede
                      : temNivelTopoPara(estanteNum)
                          ? niveisProdutoEstendido
                          : niveisProdutoPadrao;
}

int numColunasPara(int estanteNum) {
  if (ehPalete(estanteNum)) return colunasPalete;
  return estanteNum == estanteEdr300Num
      ? 1
      : estanteNum == estanteEdr300TriplaNum
          ? colunasEdr300Tripla
          : estanteNum == expositorMagnojetNum
              ? colunasTotalMagnojet
              : estanteNum == expositorNelloreNum
                  ? colunasExpositorNellore
                  : estanteNum == expositorMonitorNum
                      ? colunasExpositorMonitor
                      : estanteNum == expositorMadeiraNum
                          ? colunasExpositorMadeira
                          : ehEstanteParede(estanteNum)
                          ? colunasParede
                          : numColunasEstante;
}

/// Offset (0-based) somado ao índice local antes de virar letra. Só a
/// Estante 4 precisa, para continuar a sequência da Estante 3.
int letraOffsetPara(int estanteNum) =>
    estanteNum == 4 ? niveisProdutoPara(3) * numColunasEstante : 0;

/// Converte um índice 0-based em rótulo estilo planilha: A, B, ..., Z, AA, AB…
String letraDoIndice(int index) {
  var n = index + 1;
  var s = '';
  while (n > 0) {
    n--;
    s = String.fromCharCode(0x41 + n % 26) + s;
    n ~/= 26;
  }
  return s;
}

/// Letra (ou número) da posição de uma célula (coluna, nível) — a mesma que
/// está etiquetada fisicamente na prateleira. É o "NÚMERO NA ESTANTE" que o
/// conferente procura com o olho.
String letraEstanteCelula(int estanteNum, int coluna, int nivel) {
  // Palete: grade HORIZONTAL, 1–5 na frente, 6–10 no meio, 11–15 no fundo.
  if (ehPalete(estanteNum)) {
    return '${nivel * colunasPalete + coluna + 1}';
  }
  final nNiveis = niveisProdutoPara(estanteNum);
  // Estante Parede: números contínuos 1..72, de cima pra baixo por coluna.
  if (ehEstanteParede(estanteNum)) {
    final numero = (estanteNum - estanteParedeMin) * nNiveis * colunasParede +
        coluna * nNiveis +
        (nNiveis - 1 - nivel) +
        1;
    return '$numero';
  }
  // Estante 6: cada coluna é um módulo EDR-300 — A–F, G–L, M–R.
  if (estanteNum == estanteEdr300TriplaNum) {
    return letraDoIndice(coluna * nNiveis + (nNiveis - 1 - nivel));
  }
  // Nellore: níveis 1–5 com nº de colunas variável; nível 0 (base) numérico.
  if (estanteNum == expositorNelloreNum) {
    if (nivel == 0) return '${coluna + 1}';
    var offset = 0;
    for (var n = niveisExpositorNellore - 1; n > nivel; n--) {
      offset += colunasNivelNellore(n);
    }
    return letraDoIndice(offset + coluna);
  }
  // Monitor: base (nível 0) 1–5; prateleiras A–E, F–J, K–O.
  if (estanteNum == expositorMonitorNum) {
    if (nivel == 0) return '${coluna + 1}';
    final row = niveisExpositorMonitor - 1 - nivel;
    return letraDoIndice(row * colunasExpositorMonitor + coluna);
  }
  // MagnoJet: base numérica; ganchos primários A–X; intercalados A1, B1…
  if (estanteNum == expositorMagnojetNum) {
    if (nivel == nivelBaseMagnojet) return '${coluna + 1}';
    final row = linhasExpositorMagnojet - 1 - nivel;
    if (coluna < colunasExpositorMagnojet) {
      return letraDoIndice(row * colunasExpositorMagnojet + coluna);
    }
    final primariaVizinha = coluna - colunasExpositorMagnojet;
    return '${letraDoIndice(row * colunasExpositorMagnojet + primariaVizinha)}1';
  }
  final nColunas = numColunasPara(estanteNum);
  final offset =
      estanteNum == estanteEdr300Num ? 0 : letraOffsetPara(estanteNum);
  final row = nNiveis - 1 - nivel;
  return letraDoIndice(offset + row * nColunas + coluna);
}

// ─────────────────────────────────────────────────────────────────────────────
// Rótulos prontos para a tela
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// Áreas e ordem da caminhada
// ─────────────────────────────────────────────────────────────────────────────

/// `local_tipo` dos racks do galpão e dos paletes do barracão em
/// `estoque_localizado`. NÃO são estantes: o número é a posição do galpão
/// (1–138) ou o id do palete do barracão, e passar pela regra de estante fazia
/// o rack 121 nível 3 virar "P121·16", confundido com os paletes da loja.
const String localGalpao = 'galpao';
const String localBarracao = 'barracao';

/// As três áreas da aba Local, na ordem em que se anda.
enum AreaLocal { loja, barracao, galpao }

const Map<AreaLocal, String> nomeArea = {
  AreaLocal.loja: 'LOJA',
  AreaLocal.barracao: 'BARRACÃO',
  AreaLocal.galpao: 'GALPÃO',
};

/// Ordem da caminhada pela loja: começa na ENTRADA e vai sempre para a peça do
/// mapa 3D mais perto ainda não visitada (vizinho mais próximo). É a mesma
/// ordem da `rota_de_contagem` do MCP CAMDA Estoque (`CAMINHADA_LOJA`, em
/// `src/mapa_loja.ts`, calculada do layout do Gôndolas). Se o layout mudar,
/// copie a ordem nova de lá. 'E13' representa a Estante Parede inteira (13–18).
const List<String> caminhadaLoja = [
  'G1', 'G6', 'G2', 'G3', 'G4', 'G5', 'G7', 'G12', 'G11', 'E21', 'G10', 'G9',
  'E24', 'G8', 'E13', 'E7', 'E8', 'E6', 'E20', 'E19', 'E9', 'E2', 'E1',
];

/// Compara duas chaves [EnderecoProduto.ordemRota] item a item.
int compararOrdemRota(List<int> a, List<int> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return a.length.compareTo(b.length);
}

/// Rótulo curto etiquetado na loja: "G7", "E5", "P101".
String rotuloCurtoEstrutura(String tipo, int numero) => tipo == 'gondola'
    ? 'G$numero'
    : ehPalete(numero)
        ? 'P$numero'
        : 'E$numero';

/// Nome por extenso da estrutura. Os três expositores têm nome próprio na
/// loja — quem confere procura "o painel da MagnoJet", não "a estante 9".
String nomeEstrutura(String tipo, int numero) {
  if (tipo == 'gondola') return 'Gôndola $numero';
  if (tipo == localGalpao) return 'Galpão';
  if (tipo == localBarracao) return 'Barracão';
  if (ehPalete(numero)) return 'Palete $numero';
  if (numero == expositorMagnojetNum) return 'Expositor MagnoJet';
  if (numero == expositorNelloreNum) return 'Expositor Nellore';
  if (numero == expositorMonitorNum) return 'Expositor Monitor';
  if (numero == expositorMadeiraNum) return 'Expositor de Madeira';
  if (numero == ilhaNum) return 'Ilha de paletes';
  if (numero == mostruarioNum) return 'Mostruário';
  if (ehEstanteParede(numero)) return 'Estante Parede $numero';
  return 'Estante $numero';
}

/// Um endereço físico de um produto, já pronto para virar as duas linhas do
/// meio do card ("ESTANTE OU GÔNDOLA" / "NÚMERO NA ESTANTE").
class EnderecoProduto {
  final String produtoCodigo;
  final String localTipo; // 'gondola' | 'estante' | 'galpao' | 'barracao'
  final int localNum;
  final int faceOuColuna; // gôndola: face 1-6 | estante: coluna
  final int andarOuNivel; // gôndola: andar 0-2 | estante: nível

  /// Quantidade registrada neste endereço, quando existe linha em
  /// `estoque_localizado`. Null quando o endereço veio só do layout — o
  /// produto está cadastrado ali, mas ninguém contou a posição ainda.
  final double? quantidade;

  /// Rótulo do palete do barracão ("BAR-07"), de `barracao_enderecos.rotulo`.
  /// Só vale para [localBarracao]; sem ele, mostra o id.
  final String? rotulo;

  const EnderecoProduto({
    required this.produtoCodigo,
    required this.localTipo,
    required this.localNum,
    required this.faceOuColuna,
    required this.andarOuNivel,
    this.quantidade,
    this.rotulo,
  });

  bool get ehGondola => localTipo == 'gondola';
  bool get ehGalpao => localTipo == localGalpao;
  bool get ehBarracao => localTipo == localBarracao;

  /// Gôndolas, estantes, expositores, paletes, ilha e mostruário são LOJA.
  AreaLocal get area => ehGalpao
      ? AreaLocal.galpao
      : ehBarracao
          ? AreaLocal.barracao
          : AreaLocal.loja;

  String get _rotuloBarracao =>
      (rotulo ?? '').trim().isNotEmpty ? rotulo!.trim() : 'id $localNum';

  /// Chave de ordenação na caminhada: área (loja → barracão → galpão), peça na
  /// ordem de [caminhadaLoja] (o que não está no mapa 3D — estante 5, paletes,
  /// ilha, mostruário — vem depois, por número) e a posição dentro da peça.
  List<int> get ordemRota {
    switch (area) {
      case AreaLocal.galpao:
        // mesma posição: do rack de cima para o de baixo (o de cima sai primeiro)
        return [2, localNum, -andarOuNivel];
      case AreaLocal.barracao:
        final n = int.tryParse(_rotuloBarracao.replaceAll(RegExp(r'\D'), ''));
        return [1, n ?? localNum, 0];
      case AreaLocal.loja:
        final chave = ehGondola
            ? 'G$localNum'
            : ehEstanteParede(localNum)
                ? 'E$estanteParedeMin'
                : 'E$localNum';
        final i = caminhadaLoja.indexOf(chave);
        final fora = ehPalete(localNum)
            ? 2000 + localNum
            : localNum == ilhaNum
                ? 3000
                : localNum == mostruarioNum
                    ? 3001
                    : 1000 + localNum;
        // dentro da peça: gôndola por face e andar; estante de cima pra baixo
        return ehGondola
            ? [0, i >= 0 ? i : 999, faceOuColuna, andarOuNivel]
            : [0, i >= 0 ? i : fora, localNum, -andarOuNivel, faceOuColuna];
    }
  }

  /// Chave do endereço lógico — usada para deduplicar as três fontes
  /// (estoque_localizado, gondola_layout, estante_layout), que descrevem os
  /// mesmos lugares por caminhos diferentes.
  String get chave =>
      '$produtoCodigo|$localTipo|$localNum|$faceOuColuna|$andarOuNivel';

  /// Endereço que saiu da loja: continua no banco, mas não existe mais no
  /// chão. Sinalizado na tela em vez de escondido, para o conferente saber
  /// que o cadastro daquele produto está velho.
  bool get removido =>
      localTipo == 'estante' && estantesRemovidas.contains(localNum);

  /// Linha 1 do endereço: "Gôndola 7", "Estante Parede 15", "Palete 102".
  String get estrutura => nomeEstrutura(localTipo, localNum);

  /// Linha 2 do endereço: a posição etiquetada na prateleira.
  /// Gôndola: "Face 3 · Andar Meio". Estante: "Posição H".
  String get posicao {
    if (ehGondola) {
      final andar = andarOuNivel.clamp(0, 2);
      return 'Face $faceOuColuna · Andar ${andarNomes[andar]}';
    }
    if (ehGalpao) return 'Posição $localNum · Nível $andarOuNivel';
    if (ehBarracao) return 'Palete $_rotuloBarracao';
    if (localNum == ilhaNum) {
      return 'Espaço ${andarOuNivel + 1} · Produto ${faceOuColuna + 1}';
    }
    if (localNum == mostruarioNum) return 'Posição ${andarOuNivel + 1}';
    return 'Posição ${letraEstanteCelula(localNum, faceOuColuna, andarOuNivel)}';
  }

  /// Forma compacta usada nas listas densas e no "também em": "G7·F3·A2",
  /// "E5·H", "P101·7", "Ilha·3-2", "E23·4", "Barracão · BAR-07" e
  /// "Galpão · posição 121 · nível 3" — rack do galpão nunca vira "P" nem "E".
  String get compacto {
    if (ehGondola) {
      return '${rotuloCurtoEstrutura(localTipo, localNum)}·F$faceOuColuna·A${andarOuNivel + 1}';
    }
    if (ehGalpao) return 'Galpão · posição $localNum · nível $andarOuNivel';
    if (ehBarracao) return 'Barracão · $_rotuloBarracao';
    if (localNum == ilhaNum) {
      return 'Ilha·${andarOuNivel + 1}-${faceOuColuna + 1}';
    }
    if (localNum == mostruarioNum) return 'E$mostruarioNum·${andarOuNivel + 1}';
    return '${rotuloCurtoEstrutura(localTipo, localNum)}·'
        '${letraEstanteCelula(localNum, faceOuColuna, andarOuNivel)}';
  }
}
