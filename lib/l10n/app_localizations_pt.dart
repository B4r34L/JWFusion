// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get tagline => 'Combine seus backups em um só.';

  @override
  String get exploreTitle => 'Explorar anotações';

  @override
  String get settings => 'Configurações';

  @override
  String get dropHere => 'Solte aqui seus backups .jwlibrary';

  @override
  String get addMoreFiles => 'Adicionar mais backups';

  @override
  String get tapToAdd => 'Toque para adicionar seus backups';

  @override
  String get clickToAdd => 'Clique para adicionar seus backups';

  @override
  String get jwlibraryFiles => 'Arquivos .jwlibrary';

  @override
  String get addTwoToStart => 'Adicione dois ou mais backups para começar.';

  @override
  String get newest => 'Mais recente';

  @override
  String get remove => 'Remover';

  @override
  String mergeAddMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Adicione mais $countString para combinar',
      one: 'Adicione mais 1 para combinar',
    );
    return '$_temp0';
  }

  @override
  String mergeBackups(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Combinar $countString backups';
  }

  @override
  String get merging => 'Combinando seus backups...';

  @override
  String get fewSeconds => 'Normalmente leva alguns segundos.';

  @override
  String get cancel => 'Cancelar';

  @override
  String get stageStarting => 'Começando...';

  @override
  String stageReading(String file) {
    return 'Lendo $file';
  }

  @override
  String stageMerging(String file) {
    return 'Adicionando $file';
  }

  @override
  String get stageChecking => 'Conferindo o resultado...';

  @override
  String get stagePacking => 'Criando seu backup novo...';

  @override
  String get readyTitle => 'Seu backup combinado está pronto!';

  @override
  String get combined =>
      'Seus backups mais antigos agora estão combinados com o mais recente.';

  @override
  String get nothingNew => 'Seu backup mais recente já tinha tudo.';

  @override
  String itHolds(String notes, String highlights) {
    return 'Ele contém $notes e $highlights.';
  }

  @override
  String noteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString anotações',
      one: '1 anotação',
    );
    return '$_temp0';
  }

  @override
  String highlightCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString marcações',
      one: '1 marcação',
    );
    return '$_temp0';
  }

  @override
  String get damagedTitle => 'Este backup combinado não pode ser usado';

  @override
  String get damagedText =>
      'O arquivo novo não passou na verificação final, por isso não pode ser salvo. Seus backups originais não mudaram. Tente de novo ou use outros backups.';

  @override
  String get catNotes => 'Anotações';

  @override
  String get catHighlights => 'Marcações';

  @override
  String get catBookmarks => 'Marcadores';

  @override
  String get catAnswers => 'Respostas digitadas';

  @override
  String get catTags => 'Tags';

  @override
  String get catTagged => 'Itens com tag';

  @override
  String get catPlaylists => 'Playlists';

  @override
  String get catPlaylistItems => 'Itens de playlists';

  @override
  String get catMedia => 'Fotos e outros arquivos';

  @override
  String added(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString a mais';
  }

  @override
  String updated(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString com mudanças';
  }

  @override
  String get goodToKnow => 'É bom saber';

  @override
  String noticeNotesDiffer(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString anotações estavam diferentes nos seus backups. A versão mais recente foi mantida.',
      one: '1 anotação estava diferente nos seus backups. A versão mais recente foi mantida.',
    );
    return '$_temp0';
  }

  @override
  String noticeAnswersDiffer(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString respostas digitadas estavam diferentes. As do seu backup mais recente foram mantidas.',
      one: '1 resposta digitada estava diferente. A do seu backup mais recente foi mantida.',
    );
    return '$_temp0';
  }

  @override
  String noticeHighlightsCombined(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString marcações estavam duas vezes nas mesmas palavras. Agora há só uma de cada, com a cor do seu backup mais recente.',
      one: '1 marcação estava duas vezes nas mesmas palavras. Agora é uma só, com a cor do seu backup mais recente.',
    );
    return '$_temp0';
  }

  @override
  String noticeBookmarksFull(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString marcadores não couberam. O JW Library tem espaço para 10 em cada publicação.',
      one: '1 marcador não coube. O JW Library tem espaço para 10 em cada publicação.',
    );
    return '$_temp0';
  }

  @override
  String noticeHighlightsSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString marcações não puderam ser adicionadas porque o lugar delas não foi encontrado.',
      one: '1 marcação não pôde ser adicionada porque o lugar dela não foi encontrado.',
    );
    return '$_temp0';
  }

  @override
  String noticeNotesDetached(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString anotações foram mantidas, mas sem a marcação ou o lugar a que pertenciam.',
      one: '1 anotação foi mantida, mas sem a marcação ou o lugar a que pertencia.',
    );
    return '$_temp0';
  }

  @override
  String noticePlaylistsSkipped(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'As playlists de $countString backups mais antigos não puderam ser adicionadas.',
      one: 'As playlists de 1 backup mais antigo não puderam ser adicionadas.',
    );
    return '$_temp0';
  }

  @override
  String noticeMediaMissing(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString fotos ou outros arquivos faltavam em todos os backups.',
      one: '1 foto ou outro arquivo faltava em todos os backups.',
    );
    return '$_temp0';
  }

  @override
  String get noticeDataLeftOut =>
      'Algumas informações não puderam ser adicionadas porque seu backup mais recente não tem lugar para elas. Os detalhes dizem quais.';

  @override
  String get showDetails => 'Ver detalhes (em inglês)';

  @override
  String get hideDetails => 'Ocultar detalhes';

  @override
  String get chooseWhereToSave => 'Escolher onde salvar';

  @override
  String get saveFailed =>
      'Não foi salvo. Seu backup combinado ainda está aqui: veja se há espaço livre ou escolha outra pasta e tente de novo.';

  @override
  String savedAs(String name) {
    return 'Salvo como $name';
  }

  @override
  String get savedOnDevice => 'Salvo no seu aparelho.';

  @override
  String savedTo(String path) {
    return 'Salvo em:\n$path';
  }

  @override
  String get startNewMerge => 'Começar outra combinação';

  @override
  String get nextTitle => 'O que fazer agora';

  @override
  String get next1 => 'Abra o *JW Library* neste aparelho.';

  @override
  String get next2 =>
      'Escolha *Estudo pessoal* e depois *Backup e restauração*.';

  @override
  String get next3 =>
      'Escolha *Restaurar um backup* e procure o arquivo que você acabou de salvar.';

  @override
  String get next4 =>
      'Envie o mesmo arquivo para os outros aparelhos e restaure neles também. Assim todos ficam iguais.';

  @override
  String get nextWarning =>
      'Ao restaurar, o que está agora no JW Library é substituído. Se você adicionou algo depois de fazer os backups, primeiro faça um backup novo e combine outra vez.';

  @override
  String get sendToDevice => 'Enviar para outro aparelho';

  @override
  String get shareFailed =>
      'A opção de compartilhar não abriu. Seu backup continua salvo neste aparelho.';

  @override
  String get showInFolder => 'Mostrar o arquivo na pasta';

  @override
  String get wentWrong => 'Algo deu errado';

  @override
  String get originalsSafe => 'Seus backups originais não mudaram.';

  @override
  String get tryAgain => 'Tentar de novo';

  @override
  String errorBadBackup(String file) {
    return '\"$file\" não é um backup do JW Library ou está danificado. Remova-o e tente de novo.';
  }

  @override
  String errorNewer(String file) {
    return '\"$file\" vem de uma versão do JW Library mais nova do que esta versão do JW Fusion aceita. Nada foi combinado, para que nada se perca. Uma atualização do JW Fusion que a aceita está a caminho. Guarde seus backups, atualize o JW Fusion quando estiver disponível e combine de novo.';
  }

  @override
  String get errorMerge =>
      'Não foi possível combinar seus backups. Tente de novo.';

  @override
  String get errorGone =>
      'O arquivo combinado não está mais disponível. Combine de novo.';

  @override
  String skippedType(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString arquivos foram ignorados. Só backups .jwlibrary funcionam aqui.',
      one: '1 arquivo foi ignorado. Só backups .jwlibrary funcionam aqui.',
    );
    return '$_temp0';
  }

  @override
  String skippedSame(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString arquivos foram ignorados porque são iguais aos da sua lista.',
      one: '1 arquivo foi ignorado porque é igual a um da sua lista.',
    );
    return '$_temp0';
  }

  @override
  String skippedInvalid(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString arquivos não foram adicionados. Não parecem backups do JW Library.',
      one: '1 arquivo não foi adicionado. Não parece um backup do JW Library.',
    );
    return '$_temp0';
  }

  @override
  String get receivedBusy =>
      'Primeiro termine ou salve esta combinação e depois compartilhe o backup de novo.';

  @override
  String get findLink => 'Não encontra seu backup?';

  @override
  String get findTitle => 'Encontre seu backup';

  @override
  String get findEnding => 'O nome dos backups termina em .jwlibrary.';

  @override
  String get findMobile1 =>
      'Feche isto e toque no botão para adicionar ou escolher um backup. Seus arquivos se abrem.';

  @override
  String get findMobile2 => 'Toque na *lupa* no alto e digite *jwlibrary*.';

  @override
  String get findMobile3 =>
      'Não há nada? Toque nas *três linhas* no canto de cima para procurar em outro lugar, como *Downloads* ou o nome do seu celular.';

  @override
  String get findPc1 =>
      'Feche isto e clique no botão para adicionar ou escolher um backup. Seus arquivos se abrem.';

  @override
  String get findPc2 => 'Escolha *Downloads* à esquerda.';

  @override
  String get findPc3 =>
      'Não há nada? Escolha *Este Computador* à esquerda e digite *jwlibrary* na caixa de pesquisa no alto, à direita. Pode levar alguns minutos.';

  @override
  String get findStill => 'Ainda não apareceu?';

  @override
  String get findStill1 =>
      'Abra o JW Library e escolha *Estudo pessoal*, depois *Backup e restauração* e depois *Criar um backup*. Salve em Downloads.';

  @override
  String get findStill2 =>
      'O backup está em outro aparelho? Primeiro envie para este. Um jeito fácil é mandar por e-mail para você mesmo.';

  @override
  String get ok => 'OK';

  @override
  String updateReady(String version) {
    return 'O JW Fusion $version está pronto para baixar. É grátis, e seus backups não mudam.';
  }

  @override
  String get updateOpening =>
      'O download está abrindo no seu navegador. Quando terminar, abra o arquivo baixado e siga os passos.\n\nSe o Windows disser \"O Windows protegeu o computador\", escolha \"Mais informações\" e depois \"Executar assim mesmo\".';

  @override
  String get updateNoBrowser =>
      'Seu navegador não abriu. Para atualizar, abra o navegador e entre em jwfusion.org.';

  @override
  String get updateAvailable => 'Há uma atualização';

  @override
  String get downloadUpdate => 'Baixar atualização';

  @override
  String get notNow => 'Agora não';

  @override
  String get close => 'Fechar';

  @override
  String get checkUpdates => 'Procurar atualizações';

  @override
  String get checkUpdatesHint => 'Veja se você tem a versão mais recente.';

  @override
  String get checking => 'Procurando...';

  @override
  String get upToDate => 'Você tem a versão mais recente.';

  @override
  String get checkFailed =>
      'Não foi possível verificar. Veja se você está conectado à internet e tente de novo.';

  @override
  String get checkPlay => 'Ver no Google Play';

  @override
  String get checkPlayHint =>
      'Se aparecer o botão Atualizar lá, há uma versão mais nova.';

  @override
  String get playFailed =>
      'O Google Play não abriu. Abra o app Play Store e procure JW Fusion.';

  @override
  String version(String version) {
    return 'Versão $version';
  }

  @override
  String buildCopy(String build) {
    return 'Compilação $build. Toque para copiar.';
  }

  @override
  String get versionCopied => 'Versão copiada';

  @override
  String get appearance => 'Aparência';

  @override
  String get matchDevice => 'Igual ao meu aparelho';

  @override
  String get light => 'Claro';

  @override
  String get dark => 'Escuro';

  @override
  String get language => 'Idioma';

  @override
  String get howItWorks => 'Como funciona';

  @override
  String get howItWorksHint => 'Os três passos e o que é mantido.';

  @override
  String get how1 =>
      '*Escolha seus backups.* Adicione dois ou mais arquivos .jwlibrary, deste aparelho ou de outro.';

  @override
  String get how2 =>
      '*Combine-os.* O JW Fusion junta tudo em um arquivo novo. Seus arquivos originais nunca mudam.';

  @override
  String get how3 =>
      '*Salve o resultado.* Depois restaure no JW Library, como qualquer outro backup.';

  @override
  String get howKept => 'O que é mantido';

  @override
  String get howKeptText =>
      'As anotações, marcações, marcadores, tags e playlists de todos os seus backups são reunidos. Se uma anotação estiver diferente em dois deles, a versão mais recente é mantida.\n\nO que você apagou em um aparelho volta a aparecer se outro backup ainda tiver.';

  @override
  String get legal =>
      'O JW Fusion é uma ferramenta independente e não oficial, sem afiliação ou endosso da Watch Tower Bible and Tract Society of Pennsylvania. \"JW Library\" é uma marca registrada dessa organização. Tudo é combinado neste aparelho. Nada é enviado para a internet.';

  @override
  String get legalWindows =>
      'Ao abrir, e quando você escolhe \"Procurar atualizações\", o JW Fusion pergunta ao jwfusion.org qual é a versão mais recente. Nada sobre você ou seus backups é enviado.';

  @override
  String get exploreHeading => 'Veja um backup sem combinar';

  @override
  String get exploreIntro =>
      'Abra um backup para ler, pesquisar e salvar as anotações. Nada muda nem é enviado para a internet.';

  @override
  String get chooseBackup => 'Escolher um backup';

  @override
  String get readingBackup => 'Lendo o backup...';

  @override
  String get exploreWrongType => 'Escolha um backup .jwlibrary.';

  @override
  String get exploreInvalid =>
      'Esse arquivo não parece um backup do JW Library.';

  @override
  String get exploreGone =>
      'Não foi possível abrir esse arquivo. Talvez tenha sido movido ou apagado.';

  @override
  String get exploreUnreadable =>
      'Não foi possível ler esse backup. Tente outro arquivo.';

  @override
  String get exploreEmpty => 'Este backup não tem anotações.';

  @override
  String get changeFile => 'Trocar arquivo';

  @override
  String get searchNotes => 'Pesquise nas anotações';

  @override
  String get clearSearch => 'Limpar pesquisa';

  @override
  String matchCount(int shown, String total) {
    final intl.NumberFormat shownNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String shownString = shownNumberFormat.format(shown);

    return '$shownString de $total encontradas';
  }

  @override
  String get expandAll => 'Abrir tudo';

  @override
  String get collapseAll => 'Fechar tudo';

  @override
  String get noMatches => 'Nenhuma anotação encontrada.';

  @override
  String get noPlace => 'Anotações sem lugar';

  @override
  String get showMore => 'Ver mais';

  @override
  String get showLess => 'Ver menos';

  @override
  String get exportHint =>
      'Salve as anotações acima em um arquivo. Pesquise antes para salvar só algumas.';

  @override
  String get exportMarkdown => 'Texto (Markdown)';

  @override
  String get exportCsv => 'Planilha (CSV)';

  @override
  String get exportJson => 'Dados (JSON)';

  @override
  String get exportSaved => 'Suas anotações foram salvas.';

  @override
  String get exportFailed =>
      'As anotações não foram salvas. Veja se há espaço livre ou escolha outra pasta e tente de novo.';

  @override
  String get dialogPickMany => 'Escolha seus backups';

  @override
  String get dialogSave => 'Salve seu backup combinado';

  @override
  String get dialogSaveNotes => 'Salve suas anotações';
}
