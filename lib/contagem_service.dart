import 'package:libsql_dart/libsql_dart.dart';

import 'agrupamento.dart';
import 'enderecos.dart';
import 'gravacao_lote.dart';
import 'turso_service.dart';

export 'agrupamento.dart'
    show StatusContagem, CodigoDoGrupo, MapaProdutos, normalizarCodigo;

// ─────────────────────────────────────────────────────────────────────────────
// Conversores tolerantes
// ─────────────────────────────────────────────────────────────────────────────
// O libsql devolve INTEGER como int e REAL como double, mas colunas do banco
// da CAMDA foram criadas por três clientes diferentes ao longo do tempo
// (Streamlit, Flutter, importações) e algumas guardam número em coluna TEXT.
// Ler tudo por estes três helpers evita um cast estourando a tela inteira por
// causa de uma linha malformada.

int _asInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v.trim()) ?? 0;
  return 0;
}

double _asDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim().replaceAll(',', '.')) ?? 0;
  return 0;
}

String _asString(Object? v) => v == null ? '' : v.toString();

/// Uma divergência já aberta para o produto (tabela `divergencias`), mostrada
/// antes de registrar uma nova. Sem isso o conferente registra a mesma falta
/// duas vezes e o saldo do cooperado dobra.
class DivergenciaAberta {
  final String cooperado;
  final int delta; // negativo = falta, positivo = sobra
  final String status; // 'falta' | 'sobra'

  const DivergenciaAberta({
    required this.cooperado,
    required this.delta,
    required this.status,
  });

  String get descricao {
    final quem = cooperado.trim().isEmpty ? 'sem cooperado' : cooperado.trim();
    final tipo = status == 'sobra' ? 'sobra' : 'falta';
    return '$quem — ${delta.abs()} un ($tipo)';
  }
}

/// Um item da lista de contagem: um PRODUTO físico, com todos os seus códigos
/// somados (ver `agrupamento.dart`) e cruzado com as posições da loja.
class ItemContagem {
  /// Linhas de `contagem_itens` que este card representa — uma por código do
  /// produto que o dashboard pediu para conferir.
  final List<int> ids;

  /// Código que recebe o lançamento de divergência.
  final String codigoAncora;

  /// Todos os códigos do produto, com o saldo de cada um.
  final List<CodigoDoGrupo> codigos;

  /// False quando o parentesco entre os códigos foi deduzido pelo nome, sem
  /// respaldo do `mapa_produtos` — o total pode estar incompleto.
  final bool vinculadoNoMapa;

  final String produto;
  final String categoria;

  /// Soma dos saldos de TODOS os códigos do produto — o número que o
  /// conferente compara com a pilha na prateleira.
  final int qtdEstoque;

  final StatusContagem status;
  final String motivo;
  final String observacoes;

  /// Onde o produto está na loja, vindo do app Gôndolas. Reúne os endereços
  /// de todos os códigos do grupo.
  final List<EnderecoProduto> enderecos;

  const ItemContagem({
    required this.ids,
    required this.codigoAncora,
    required this.codigos,
    required this.vinculadoNoMapa,
    required this.produto,
    required this.categoria,
    required this.qtdEstoque,
    required this.status,
    required this.motivo,
    required this.observacoes,
    required this.enderecos,
  });

  /// Identidade estável do card para as chaves de widget e o controle de
  /// gravação em andamento.
  int get id => ids.isEmpty ? codigoAncora.hashCode : ids.first;

  bool get temVariosCodigos => codigos.length > 1;

  ItemContagem _copiaCom({
    List<EnderecoProduto>? enderecos,
    StatusContagem? status,
  }) =>
      ItemContagem(
        ids: ids,
        codigoAncora: codigoAncora,
        codigos: codigos,
        vinculadoNoMapa: vinculadoNoMapa,
        produto: produto,
        categoria: categoria,
        qtdEstoque: qtdEstoque,
        status: status ?? this.status,
        motivo: motivo,
        observacoes: observacoes,
        enderecos: enderecos ?? this.enderecos,
      );

  ItemContagem comEnderecos(List<EnderecoProduto> novos) =>
      _copiaCom(enderecos: novos);

  /// Cópia com o novo status, aplicada na tela logo após a gravação dar
  /// certo. Evita recarregar a lista inteira do banco a cada item conferido —
  /// com rede de loja, esse recarregamento é a diferença entre conferir num
  /// ritmo e esperar a cada toque.
  ItemContagem comStatus(StatusContagem novo) => _copiaCom(status: novo);

  /// Endereços que ainda existem no chão da loja. Os de estante removida
  /// continuam na lista completa (`enderecos`) para o card poder avisar que o
  /// cadastro está velho, mas não servem de destino.
  List<EnderecoProduto> get enderecosValidos =>
      enderecos.where((e) => !e.removido).toList();

  bool get temEnderecoRemovido => enderecos.any((e) => e.removido);
}

/// Resumo da lista para o cabeçalho.
class ResumoContagem {
  final int total;
  final int certas;
  final int divergencias;
  final int pendentes;

  const ResumoContagem({
    required this.total,
    required this.certas,
    required this.divergencias,
    required this.pendentes,
  });

  bool get concluida => total > 0 && pendentes == 0;

  factory ResumoContagem.de(List<ItemContagem> itens) => ResumoContagem(
        total: itens.length,
        certas: itens.where((i) => i.status == StatusContagem.certa).length,
        divergencias:
            itens.where((i) => i.status == StatusContagem.divergencia).length,
        pendentes:
            itens.where((i) => i.status == StatusContagem.pendente).length,
      );
}

/// Lista de contagem carregada do banco, com o resumo já calculado.
class ListaContagem {
  final List<ItemContagem> itens;
  final ResumoContagem resumo;

  const ListaContagem({required this.itens, required this.resumo});

  static const ListaContagem vazia = ListaContagem(
    itens: [],
    resumo: ResumoContagem(total: 0, certas: 0, divergencias: 0, pendentes: 0),
  );
}

class ContagemService {
  static final ContagemService _instance = ContagemService._internal();
  factory ContagemService() => _instance;
  ContagemService._internal();

  Future<LibsqlClient?> _conexao() async {
    if (!await TursoService().garantirConexao()) return null;
    return TursoService().client;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Leitura
  // ───────────────────────────────────────────────────────────────────────────

  /// Carrega a lista de contagem, agrupa os códigos do mesmo produto e cruza
  /// cada item com as posições do app Gôndolas.
  ///
  /// Tem prazo ([TursoService.timeoutLeitura]) por tentativa. Se a primeira
  /// estourar ou falhar, as conexões de leitura são trocadas por novas e a
  /// lista é pedida mais uma vez: quase sempre o que travou foi um socket
  /// morto guardado pelo cliente HTTP (ver
  /// [TursoService.renovarConexoesLeitura]), e insistir nele só repetiria o
  /// erro. Falhou de novo, lança e a tela avisa.
  Future<ListaContagem> carregar() async {
    try {
      return await _carregarLista().timeout(TursoService.timeoutLeitura);
    } catch (_) {
      if (!await TursoService().renovarConexoesLeitura()) rethrow;
      return _carregarLista().timeout(TursoService.timeoutLeitura);
    }
  }

  Future<ListaContagem> _carregarLista() async {
    final client = await _conexao();
    if (client == null) return ListaContagem.vazia;

    // As consultas não dependem uma da outra, então saem todas de uma vez,
    // espalhadas pelas conexões de leitura (ver TursoService.clientesLeitura).
    // Em fila, numa conexão só, eram 14 idas ao servidor uma atrás da outra;
    // assim a espera é a da consulta mais lenta, não a soma de todas.
    //
    // Consultas que caem na MESMA conexão continuam em fila dentro dela, por
    // isso a mais pesada (linhas) fica sozinha na primeira.
    final leitores = TursoService().clientesLeitura;
    LibsqlClient leitor(int i) =>
        leitores.isEmpty ? client : leitores[i % leitores.length];

    final fLinhas = _carregarLinhas(leitor(0));
    // O mestre inteiro é preciso porque o código irmão pode NÃO estar na
    // lista de contagem: no PHOSFIX só o `222534` foi pedido, e é o
    // `US222534` que carrega 73 das 84 unidades da prateleira.
    final fMestre = _carregarMestre(leitor(1));
    final fMapa = _carregarMapa(leitor(2));
    final fEnderecos = _carregarEnderecos(
      localizado: leitor(3),
      estante: leitor(1),
      gondola: leitor(3),
    );

    // Future.wait com eagerError: uma falha em `linhas` aparece na hora, e
    // as demais (que já engolem os próprios erros) não ficam sem dono.
    await Future.wait<void>([fLinhas, fMestre, fMapa, fEnderecos],
        eagerError: true);

    final linhas = await fLinhas;
    if (linhas.isEmpty) return ListaContagem.vazia;

    final mestre = await fMestre;
    final mapa = await fMapa;

    final agrupados =
        agruparItens(linhas: linhas, mestre: mestre, mapa: mapa);

    final enderecos = await fEnderecos;
    final itens = [
      for (final g in agrupados)
        ItemContagem(
          ids: g.ids,
          codigoAncora: g.codigoAncora,
          codigos: g.codigos,
          vinculadoNoMapa: g.vinculadoNoMapa,
          produto: g.produto,
          categoria: g.categoria,
          qtdEstoque: g.qtdEstoque,
          status: g.status,
          motivo: g.motivo,
          observacoes: g.observacoes,
          // Endereço de QUALQUER código do produto: é uma pilha só na
          // prateleira, e quem está endereçado no Gôndolas costuma ser o
          // código irmão, não o que veio na lista.
          enderecos: _enderecosDoGrupo(g.codigos, enderecos),
        ),
    ];

    return ListaContagem(itens: itens, resumo: ResumoContagem.de(itens));
  }

  static List<EnderecoProduto> _enderecosDoGrupo(
    List<CodigoDoGrupo> codigos,
    Map<String, List<EnderecoProduto>> porCodigo,
  ) {
    final vistos = <String>{};
    final juntos = <EnderecoProduto>[];
    for (final c in codigos) {
      for (final e in porCodigo[c.codigo] ?? const <EnderecoProduto>[]) {
        // Dedup pelo endereço físico, ignorando o código: dois códigos do
        // mesmo produto endereçados na mesma prateleira são um lugar só.
        final chave = '${e.localTipo}|${e.localNum}|'
            '${e.faceOuColuna}|${e.andarOuNivel}';
        if (vistos.add(chave)) juntos.add(e);
      }
    }
    // Na ordem da caminhada: loja (pelo mapa 3D) → barracão → galpão. O
    // primeiro é o endereço em destaque no card e o que decide o grupo na aba
    // Local; os outros vão para o "também em".
    juntos.sort((a, b) => compararOrdemRota(a.ordemRota, b.ordemRota));
    return juntos;
  }

  Future<List<LinhaContagem>> _carregarLinhas(LibsqlClient client) async {
    // Espelha o SELECT de get_contagem_itens() no dashboard, inclusive a CTE
    // que pega o cooperado da divergência mais recente — é ele que aparece na
    // observação do card quando o produto não tem observação no cadastro.
    const sql = '''
      WITH last_div AS (
        SELECT UPPER(TRIM(codigo)) AS cod,
               cooperado,
               ROW_NUMBER() OVER (
                 PARTITION BY UPPER(TRIM(codigo))
                 ORDER BY criado_em DESC
               ) AS rn
        FROM divergencias
      )
      SELECT ci.id, ci.codigo, ci.produto, ci.categoria, ci.qtd_estoque,
             ci.status, ci.motivo,
             COALESCE(
               NULLIF(TRIM(em.observacoes), ''),
               NULLIF(TRIM(em.nota), ''),
               ld.cooperado,
               ''
             ) AS observacoes
      FROM contagem_itens ci
      LEFT JOIN estoque_mestre em
             ON UPPER(TRIM(em.codigo)) = UPPER(TRIM(ci.codigo))
      LEFT JOIN last_div ld
             ON ld.cod = UPPER(TRIM(ci.codigo)) AND ld.rn = 1
      ORDER BY ci.categoria, ci.produto
    ''';

    // `observacoes` é uma coluna adicionada por migração no dashboard e pode
    // não existir em bases mais antigas. Se faltar, refaz sem ela em vez de
    // deixar a tela vazia — a observação é enfeite, a lista não é.
    List<dynamic> rows;
    try {
      rows = (await (await client.prepare(sql)).query()) as List<dynamic>;
    } catch (_) {
      const fallback = '''
        SELECT ci.id, ci.codigo, ci.produto, ci.categoria, ci.qtd_estoque,
               ci.status, ci.motivo, '' AS observacoes
        FROM contagem_itens ci
        ORDER BY ci.categoria, ci.produto
      ''';
      rows = (await (await client.prepare(fallback)).query()) as List<dynamic>;
    }

    return [
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>)
          LinhaContagem(
            id: _asInt(row['id']),
            codigo: _asString(row['codigo']).trim(),
            produto: _asString(row['produto']).trim(),
            categoria: _asString(row['categoria']).trim(),
            qtdEstoque: _asInt(row['qtd_estoque']),
            status: statusDe(_asString(row['status'])),
            motivo: _asString(row['motivo']).trim(),
            observacoes: _asString(row['observacoes']).trim(),
          ),
    ];
  }

  /// `estoque_mestre` reduzido a três colunas. É a tabela que revela os
  /// códigos irmãos ausentes da lista de contagem.
  Future<List<LinhaMestre>> _carregarMestre(LibsqlClient client) async {
    try {
      const sql = 'SELECT codigo, produto, qtd_sistema FROM estoque_mestre';
      final rows = (await (await client.prepare(sql)).query()) as List<dynamic>;
      return [
        for (final dynamic row in rows)
          if (row is Map<String, dynamic>)
            LinhaMestre(
              codigo: _asString(row['codigo']).trim(),
              produto: _asString(row['produto']).trim(),
              qtdSistema: _asInt(row['qtd_sistema']),
            ),
      ];
    } catch (_) {
      // Sem o mestre a contagem ainda funciona, código a código, sem soma.
      return const [];
    }
  }

  /// Vínculo explícito entre códigos (`mapa_produtos` +
  /// `mapa_produtos_codigos`), criado pelo dashboard em `db_mapa.py`. Pode
  /// não existir — nesse caso o agrupamento cai para o nome do produto.
  Future<MapaProdutos> _carregarMapa(LibsqlClient client) async {
    final produtoPorCodigo = <String, String>{};
    final principalPorProduto = <String, String>{};
    try {
      const sqlPrincipal =
          'SELECT produto_id, codigo FROM mapa_produtos WHERE codigo IS NOT NULL';
      final principais =
          (await (await client.prepare(sqlPrincipal)).query()) as List<dynamic>;
      for (final dynamic row in principais) {
        if (row is! Map<String, dynamic>) continue;
        final id = _asString(row['produto_id']).trim();
        final cod = normalizarCodigo(_asString(row['codigo']));
        if (id.isEmpty || cod.isEmpty) continue;
        principalPorProduto[id] = cod;
        produtoPorCodigo[cod] = id;
      }

      const sqlSecundarios =
          'SELECT produto_id, codigo FROM mapa_produtos_codigos';
      final secundarios = (await (await client.prepare(sqlSecundarios)).query())
          as List<dynamic>;
      for (final dynamic row in secundarios) {
        if (row is! Map<String, dynamic>) continue;
        final id = _asString(row['produto_id']).trim();
        final cod = normalizarCodigo(_asString(row['codigo']));
        if (id.isEmpty || cod.isEmpty) continue;
        produtoPorCodigo[cod] = id;
      }
    } catch (_) {
      // Banco sem as tabelas do mapa: o agrupamento por nome dá conta dos
      // casos conhecidos (prefixos US e 100).
      return MapaProdutos.vazio;
    }
    return MapaProdutos(
      produtoPorCodigo: produtoPorCodigo,
      principalPorProduto: principalPorProduto,
    );
  }

  /// Posições de todos os produtos da lista de contagem, indexadas pelo
  /// código normalizado.
  ///
  /// São TRÊS fontes, e todas importam:
  /// - `estoque_localizado`: endereço + quantidade contada ali (app Gôndolas);
  /// - `estante_layout` e `gondola_layout`: onde o produto está cadastrado,
  ///   mesmo que ninguém tenha contado a posição ainda.
  ///
  /// Um produto endereçado mas nunca contado só aparece nas duas últimas — e é
  /// justamente quem mais precisa aparecer na tela do conferente.
  Future<Map<String, List<EnderecoProduto>>> _carregarEnderecos({
    required LibsqlClient localizado,
    required LibsqlClient estante,
    required LibsqlClient gondola,
  }) async {
    // As três consultas varrem a tabela inteira em vez de filtrar pela
    // contagem: agora que os endereços são procurados por TODOS os códigos do
    // grupo — inclusive os que não estão em `contagem_itens` —, um JOIN com
    // ela deixaria de fora justamente o irmão endereçado.
    //
    // Saem juntas, cada uma na conexão que recebeu; a ordem só importa na
    // hora de juntar, logo abaixo.
    final fLocalizado = _enderecosLocalizados(localizado);
    final fEstante = _enderecosEstante(estante);
    final fGondola = _enderecosGondola(gondola);

    final porCodigo = <String, List<EnderecoProduto>>{};
    final vistos = <String>{};

    // `estoque_localizado` (endereço COM quantidade) entra primeiro para que
    // a deduplicação preserve a quantidade quando o mesmo endereço também
    // estiver no layout.
    for (final lista in [await fLocalizado, await fEstante, await fGondola]) {
      for (final e in lista) {
        if (!vistos.add(e.chave)) continue;
        porCodigo
            .putIfAbsent(normalizarCodigo(e.produtoCodigo), () => [])
            .add(e);
      }
    }
    return porCodigo;
  }

  /// `estoque_localizado` — endereço + quantidade contada ali (app Gôndolas).
  Future<List<EnderecoProduto>> _enderecosLocalizados(
      LibsqlClient client) async {
    try {
      const sql = '''
        SELECT produto_codigo, local_tipo, local_num,
               face_ou_coluna, andar_ou_nivel, quantidade
        FROM estoque_localizado
      ''';
      final rows = (await (await client.prepare(sql)).query()) as List<dynamic>;
      // Rótulo de cada palete do barracão ("BAR-07"): em estoque_localizado o
      // local_num do barracão é o id de barracao_enderecos, não o rótulo.
      final rotulosBarracao = <int, String>{};
      try {
        final rotulos = (await (await client
                .prepare('SELECT id, rotulo FROM barracao_enderecos'))
            .query()) as List<dynamic>;
        for (final dynamic row in rotulos) {
          if (row is! Map<String, dynamic>) continue;
          rotulosBarracao[_asInt(row['id'])] = _asString(row['rotulo']).trim();
        }
      } catch (_) {
        // Banco sem o barracão: o endereço mostra o id.
      }
      final enderecos = <EnderecoProduto>[];
      for (final dynamic row in rows) {
        if (row is! Map<String, dynamic>) continue;
        // O local_tipo vai como está: galpão e barracão NÃO são estantes.
        // Tratá-los como estante fazia o rack 121 do galpão, nível 3, virar
        // "P121·16" pela regra dos paletes da loja (101+).
        final tipo = _asString(row['local_tipo']).trim().toLowerCase();
        final localTipo = switch (tipo) {
          'gondola' => 'gondola',
          localGalpao => localGalpao,
          localBarracao => localBarracao,
          _ => 'estante',
        };
        final localNum = _asInt(row['local_num']);
        enderecos.add(EnderecoProduto(
          produtoCodigo: _asString(row['produto_codigo']).trim(),
          localTipo: localTipo,
          localNum: localNum,
          faceOuColuna: _asInt(row['face_ou_coluna']),
          andarOuNivel: _asInt(row['andar_ou_nivel']),
          quantidade: _asDouble(row['quantidade']),
          rotulo: localTipo == localBarracao ? rotulosBarracao[localNum] : null,
        ));
      }
      return enderecos;
    } catch (_) {
      // Banco sem as tabelas do app Gôndolas: a contagem funciona sem
      // endereço, apenas sem as duas linhas do meio do card.
      return const [];
    }
  }

  /// `estante_layout` — cadastro de posição em estante/expositor/palete.
  /// `slot` é ignorado: dois slots da mesma célula são a mesma posição
  /// etiquetada na prateleira, e repetir "Posição H" três vezes no card não
  /// ajuda ninguém.
  Future<List<EnderecoProduto>> _enderecosEstante(LibsqlClient client) async {
    try {
      const sql = '''
        SELECT DISTINCT produto_codigo, estante_num, coluna, nivel
        FROM estante_layout
      ''';
      final rows = (await (await client.prepare(sql)).query()) as List<dynamic>;
      return [
        for (final dynamic row in rows)
          if (row is Map<String, dynamic>)
            EnderecoProduto(
              produtoCodigo: _asString(row['produto_codigo']).trim(),
              localTipo: 'estante',
              localNum: _asInt(row['estante_num']),
              faceOuColuna: _asInt(row['coluna']),
              andarOuNivel: _asInt(row['nivel']),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// `gondola_layout` — a face não é persistida, é derivada de pos_x/pos_z
  /// (mesma regra do app Gôndolas, ver faceFromPos).
  Future<List<EnderecoProduto>> _enderecosGondola(LibsqlClient client) async {
    try {
      const sql = '''
        SELECT produto_codigo, gondola_num, andar, pos_x, pos_z
        FROM gondola_layout
      ''';
      final rows = (await (await client.prepare(sql)).query()) as List<dynamic>;
      return [
        for (final dynamic row in rows)
          if (row is Map<String, dynamic>)
            EnderecoProduto(
              produtoCodigo: _asString(row['produto_codigo']).trim(),
              localTipo: 'gondola',
              localNum: _asInt(row['gondola_num']),
              faceOuColuna:
                  faceFromPos(_asDouble(row['pos_x']), _asDouble(row['pos_z'])),
              andarOuNivel: _asInt(row['andar']),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Divergências ainda abertas para o produto — em qualquer um dos seus
  /// códigos. O dashboard mostra isso antes de registrar outra, para o
  /// conferente escolher entre confirmar a que já existe ou somar uma nova.
  Future<List<DivergenciaAberta>> divergenciasAbertas(
      ItemContagem item) async {
    final client = await _conexao();
    if (client == null) return const [];
    final abertas = <DivergenciaAberta>[];
    if (item.codigos.isEmpty) return abertas;
    // Uma consulta só para todos os códigos, com prazo curto: é um aviso
    // antes de registrar, e não pode prender a folha de divergência quando
    // a rede está ruim.
    final marcas = List.filled(item.codigos.length, 'UPPER(TRIM(?))').join(', ');
    try {
      Future<dynamic> consultar() async {
        final stmt = await client.prepare(
          'SELECT cooperado, delta, status FROM divergencias '
          'WHERE UPPER(TRIM(codigo)) IN ($marcas)',
        );
        return stmt
            .query(positional: [for (final c in item.codigos) c.codigo]);
      }

      final rows = (await consultar().timeout(const Duration(seconds: 10)))
          as List<dynamic>;
      for (final dynamic row in rows) {
        if (row is! Map<String, dynamic>) continue;
        abertas.add(DivergenciaAberta(
          cooperado: _asString(row['cooperado']),
          delta: _asInt(row['delta']),
          status: _asString(row['status']),
        ));
      }
    } catch (_) {
      // Sem a consulta a folha abre sem o aviso — melhor do que travada.
    }
    return abertas;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Escrita
  // ───────────────────────────────────────────────────────────────────────────

  /// Monta a conferência "OK ✓" para a fila.
  ///
  /// Resolve TODAS as linhas de `contagem_itens` do produto e limpa a
  /// situação de TODOS os seus códigos: a pilha foi conferida por inteiro, e
  /// deixar o código irmão pendente pediria uma segunda contagem da mesma
  /// prateleira. O SQL está em [OperacaoContagem.comandos].
  Future<OperacaoContagem> operacaoCerta(ItemContagem item) async =>
      OperacaoContagem(
        uuid: novoUuid(),
        tipo: TipoOperacao.certa,
        banco: await _bancoAtual(),
        criadaEm: DateTime.now(),
        ids: item.ids,
        codigos: [for (final c in item.codigos) c.codigo],
        produto: item.produto,
        categoria: item.categoria,
      );

  /// Monta a divergência — o botão "DIVERGÊNCIA" — para a fila.
  ///
  /// [qtdDivergindo] é sempre positiva; [sobra] diz o sentido, e os dois se
  /// referem ao TOTAL do produto (soma de todos os códigos).
  ///
  /// A diferença é lançada num código só, o [ItemContagem.codigoAncora]: a
  /// pilha na prateleira não distingue código, mas `estoque_mestre` e
  /// `divergencias` são por código e é preciso escolher um. Os irmãos ficam
  /// com o saldo intacto, então a soma do produto continua batendo com o que
  /// foi contado.
  Future<OperacaoContagem> operacaoDivergencia({
    required ItemContagem item,
    required int qtdDivergindo,
    required bool sobra,
    required String motivo,
    bool confirmarApenas = false,
  }) async {
    // Saldo do próprio código âncora — a diferença do produto é aplicada
    // sobre ele, não sobre o total.
    final ancora = item.codigos.firstWhere(
      (c) => c.codigo == item.codigoAncora,
      orElse: () => CodigoDoGrupo(
        codigo: item.codigoAncora,
        quantidade: item.qtdEstoque,
        naLista: true,
      ),
    );
    return OperacaoContagem(
      uuid: novoUuid(),
      tipo: TipoOperacao.divergencia,
      banco: await _bancoAtual(),
      criadaEm: DateTime.now(),
      ids: item.ids,
      codigos: [for (final c in item.codigos) c.codigo],
      produto: item.produto,
      categoria: item.categoria,
      codigoAncora: ancora.codigo,
      qtdAncora: ancora.quantidade,
      qtdDivergindo: qtdDivergindo.abs(),
      sobra: sobra,
      motivo: motivo.trim(),
      confirmarApenas: confirmarApenas,
    );
  }

  /// O banco em que a conferência está sendo feita: o conectado, ou o
  /// configurado quando a conexão ainda não subiu.
  Future<String> _bancoAtual() async =>
      TursoService().urlAtiva ?? (await TursoService().lerCredenciais()).$1;
}
