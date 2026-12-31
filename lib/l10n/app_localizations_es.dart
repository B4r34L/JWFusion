// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get tagline => 'Combina tus copias de seguridad en una sola.';

  @override
  String get exploreTitle => 'Explorar notas';

  @override
  String get settings => 'Configuración';

  @override
  String get dropHere => 'Suelta aquí tus copias .jwlibrary';

  @override
  String get addMoreFiles => 'Agregar más copias';

  @override
  String get tapToAdd => 'Toca para agregar tus copias de seguridad';

  @override
  String get clickToAdd => 'Haz clic para agregar tus copias de seguridad';

  @override
  String get jwlibraryFiles => 'Archivos .jwlibrary';

  @override
  String get addTwoToStart => 'Agrega dos copias o más para empezar.';

  @override
  String get newest => 'Más reciente';

  @override
  String get remove => 'Quitar';

  @override
  String mergeAddMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Agrega $countString más para combinar',
      one: 'Agrega 1 más para combinar',
    );
    return '$_temp0';
  }

  @override
  String mergeBackups(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Combinar $countString copias';
  }

  @override
  String get merging => 'Combinando tus copias...';

  @override
  String get fewSeconds => 'Normalmente tarda unos segundos.';

  @override
  String get cancel => 'Cancelar';

  @override
  String get stageStarting => 'Empezando...';

  @override
  String stageReading(String file) {
    return 'Leyendo $file';
  }

  @override
  String stageMerging(String file) {
    return 'Agregando $file';
  }

  @override
  String get stageChecking => 'Revisando el resultado...';

  @override
  String get stagePacking => 'Creando tu copia nueva...';

  @override
  String get readyTitle => '¡Tu copia combinada está lista!';

  @override
  String get combined =>
      'Tus copias anteriores ya están combinadas con la más reciente.';

  @override
  String get nothingNew => 'Tu copia más reciente ya lo tenía todo.';

  @override
  String itHolds(String notes, String highlights) {
    return 'Contiene $notes y $highlights.';
  }

  @override
  String noteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString notas',
      one: '1 nota',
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
      other: '$countString resaltados',
      one: '1 resaltado',
    );
    return '$_temp0';
  }

  @override
  String get damagedTitle => 'Esta copia combinada no se puede usar';

  @override
  String get damagedText =>
      'El archivo nuevo no pasó la revisión final, así que no se puede guardar. Tus copias originales no cambiaron. Inténtalo de nuevo o usa otras copias.';

  @override
  String get catNotes => 'Notas';

  @override
  String get catHighlights => 'Resaltados';

  @override
  String get catBookmarks => 'Marcadores';

  @override
  String get catAnswers => 'Respuestas escritas';

  @override
  String get catTags => 'Etiquetas';

  @override
  String get catTagged => 'Elementos con etiqueta';

  @override
  String get catPlaylists => 'Listas de reproducción';

  @override
  String get catPlaylistItems => 'Elementos de listas de reproducción';

  @override
  String get catMedia => 'Fotos y otros archivos';

  @override
  String added(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString más';
  }

  @override
  String updated(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString con cambios';
  }

  @override
  String get goodToKnow => 'Conviene saber';

  @override
  String noticeNotesDiffer(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString notas eran diferentes en tus copias. Se conservó la versión más reciente.',
      one: '1 nota era diferente en tus copias. Se conservó la versión más reciente.',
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
          '$countString respuestas escritas eran diferentes. Se conservaron las de tu copia más reciente.',
      one: '1 respuesta escrita era diferente. Se conservó la de tu copia más reciente.',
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
          '$countString resaltados estaban dos veces en las mismas palabras. Ahora hay uno solo de cada uno, con el color de tu copia más reciente.',
      one: '1 resaltado estaba dos veces en las mismas palabras. Ahora es uno solo, con el color de tu copia más reciente.',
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
          '$countString marcadores no cupieron. JW Library tiene espacio para 10 en cada publicación.',
      one: '1 marcador no cupo. JW Library tiene espacio para 10 en cada publicación.',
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
          '$countString resaltados no se pudieron agregar porque no se encontró su lugar.',
      one: '1 resaltado no se pudo agregar porque no se encontró su lugar.',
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
          '$countString notas se conservaron, pero sin el resaltado o el lugar al que pertenecían.',
      one: '1 nota se conservó, pero sin el resaltado o el lugar al que pertenecía.',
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
          'Las listas de reproducción de $countString copias anteriores no se pudieron agregar.',
      one: 'Las listas de reproducción de 1 copia anterior no se pudieron agregar.',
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
          '$countString fotos u otros archivos faltaban en todas las copias.',
      one: '1 foto u otro archivo faltaba en todas las copias.',
    );
    return '$_temp0';
  }

  @override
  String get noticeDataLeftOut =>
      'Parte de la información no se pudo agregar porque tu copia más reciente no tiene lugar para ella. Los detalles dicen cuál.';

  @override
  String get showDetails => 'Ver detalles (en inglés)';

  @override
  String get hideDetails => 'Ocultar detalles';

  @override
  String get chooseWhereToSave => 'Elegir dónde guardarla';

  @override
  String get saveFailed =>
      'No se guardó. Tu copia combinada sigue aquí: revisa que haya espacio libre o elige otra carpeta, e inténtalo de nuevo.';

  @override
  String savedAs(String name) {
    return 'Guardada como $name';
  }

  @override
  String get savedOnDevice => 'Guardada en tu dispositivo.';

  @override
  String savedTo(String path) {
    return 'Guardada en:\n$path';
  }

  @override
  String get startNewMerge => 'Empezar otra combinación';

  @override
  String get nextTitle => 'Qué hacer ahora';

  @override
  String get next1 => 'Abre *JW Library* en este dispositivo.';

  @override
  String get next2 =>
      'Elige *Estudio personal* y luego *Copia de seguridad y restauración*.';

  @override
  String get next3 =>
      'Elige *Restaurar una copia de seguridad* y busca el archivo que acabas de guardar.';

  @override
  String get next4 =>
      'Envía el mismo archivo a tus otros dispositivos y restáuralo allí también. Así todos quedan iguales.';

  @override
  String get nextWarning =>
      'Al restaurar, se reemplaza lo que hay ahora en JW Library. Si agregaste algo después de hacer tus copias, primero haz una copia nueva y combina otra vez.';

  @override
  String get sendToDevice => 'Enviar a otro dispositivo';

  @override
  String get shareFailed =>
      'No se abrió la opción de compartir. Tu copia sigue guardada en este dispositivo.';

  @override
  String get showInFolder => 'Mostrar el archivo en su carpeta';

  @override
  String get wentWrong => 'Algo salió mal';

  @override
  String get originalsSafe => 'Tus copias originales no cambiaron.';

  @override
  String get tryAgain => 'Intentar de nuevo';

  @override
  String errorBadBackup(String file) {
    return '\"$file\" no es una copia de JW Library o está dañada. Quítala e inténtalo de nuevo.';
  }

  @override
  String errorNewer(String file) {
    return '\"$file\" viene de una versión de JW Library más nueva que las que esta versión de JW Fusion admite. No se combinó nada, para que no se pierda información. Pronto habrá una actualización de JW Fusion que la admita. Guarda tus copias, actualiza JW Fusion cuando esté disponible y combina otra vez.';
  }

  @override
  String get errorMerge =>
      'Tus copias no se pudieron combinar. Inténtalo de nuevo.';

  @override
  String get errorGone =>
      'El archivo combinado ya no está disponible. Combina otra vez.';

  @override
  String skippedType(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Se omitieron $countString archivos. Aquí solo funcionan las copias .jwlibrary.',
      one: 'Se omitió 1 archivo. Aquí solo funcionan las copias .jwlibrary.',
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
          'Se omitieron $countString archivos porque son iguales a los de tu lista.',
      one: 'Se omitió 1 archivo porque es igual a uno de tu lista.',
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
          'No se agregaron $countString archivos. No parecen copias de JW Library.',
      one: 'No se agregó 1 archivo. No parece una copia de JW Library.',
    );
    return '$_temp0';
  }

  @override
  String get receivedBusy =>
      'Primero termina o guarda esta combinación y luego comparte la copia otra vez.';

  @override
  String get findLink => '¿No encuentras tu copia?';

  @override
  String get findTitle => 'Encuentra tu copia';

  @override
  String get findEnding => 'El nombre de las copias termina en .jwlibrary.';

  @override
  String get findMobile1 =>
      'Cierra esto y toca el botón para agregar o elegir una copia. Se abren tus archivos.';

  @override
  String get findMobile2 => 'Toca la *lupa* de arriba y escribe *jwlibrary*.';

  @override
  String get findMobile3 =>
      '¿No hay nada? Toca las *tres líneas* de la esquina de arriba para buscar en otro lugar, como *Descargas* o el nombre de tu teléfono.';

  @override
  String get findPc1 =>
      'Cierra esto y haz clic en el botón para agregar o elegir una copia. Se abren tus archivos.';

  @override
  String get findPc2 => 'Elige *Descargas* a la izquierda.';

  @override
  String get findPc3 =>
      '¿No hay nada? Elige *Este equipo* a la izquierda y escribe *jwlibrary* en el cuadro de búsqueda de arriba a la derecha. Puede tardar unos minutos.';

  @override
  String get findStill => '¿Sigue sin aparecer?';

  @override
  String get findStill1 =>
      'Abre JW Library y elige *Estudio personal*, luego *Copia de seguridad y restauración* y luego *Crear una copia de seguridad*. Guárdala en Descargas.';

  @override
  String get findStill2 =>
      '¿La copia está en otro dispositivo? Primero envíala a este. Una forma fácil es mandártela por correo electrónico.';

  @override
  String get ok => 'Aceptar';

  @override
  String updateReady(String version) {
    return 'JW Fusion $version está listo para descargar. Es gratis y tus copias no cambian.';
  }

  @override
  String get updateOpening =>
      'La descarga se está abriendo en tu navegador. Cuando termine, abre el archivo descargado y sigue los pasos.\n\nSi Windows dice \"Windows protegió su PC\", elige \"Más información\" y luego \"Ejecutar de todas formas\".';

  @override
  String get updateNoBrowser =>
      'Tu navegador no se abrió. Para actualizar, abre el navegador y entra en jwfusion.org.';

  @override
  String get updateAvailable => 'Hay una actualización';

  @override
  String get downloadUpdate => 'Descargar actualización';

  @override
  String get notNow => 'Ahora no';

  @override
  String get close => 'Cerrar';

  @override
  String get checkUpdates => 'Buscar actualizaciones';

  @override
  String get checkUpdatesHint => 'Mira si tienes la última versión.';

  @override
  String get checking => 'Buscando...';

  @override
  String get upToDate => 'Tienes la última versión.';

  @override
  String get checkFailed =>
      'No se pudo comprobar. Revisa que tengas internet e inténtalo de nuevo.';

  @override
  String get checkPlay => 'Ver en Google Play';

  @override
  String get checkPlayHint =>
      'Si allí ves el botón Actualizar, hay una versión más nueva.';

  @override
  String get playFailed =>
      'Google Play no se abrió. Abre la app Play Store y busca JW Fusion.';

  @override
  String version(String version) {
    return 'Versión $version';
  }

  @override
  String buildCopy(String build) {
    return 'Compilación $build. Toca para copiar.';
  }

  @override
  String get versionCopied => 'Versión copiada';

  @override
  String get appearance => 'Apariencia';

  @override
  String get matchDevice => 'Igual que mi dispositivo';

  @override
  String get light => 'Claro';

  @override
  String get dark => 'Oscuro';

  @override
  String get language => 'Idioma';

  @override
  String get howItWorks => 'Cómo funciona';

  @override
  String get howItWorksHint => 'Los tres pasos y qué se conserva.';

  @override
  String get how1 =>
      '*Elige tus copias.* Agrega dos archivos .jwlibrary o más, de este dispositivo o de otro.';

  @override
  String get how2 =>
      '*Combínalas.* JW Fusion las junta en un archivo nuevo. Tus archivos originales nunca cambian.';

  @override
  String get how3 =>
      '*Guarda el resultado.* Luego restáuralo en JW Library, como cualquier otra copia.';

  @override
  String get howKept => 'Qué se conserva';

  @override
  String get howKeptText =>
      'Se juntan las notas, los resaltados, los marcadores, las etiquetas y las listas de reproducción de todas tus copias. Si una nota es diferente en dos de ellas, se conserva la versión más reciente.\n\nLo que borraste en un dispositivo vuelve a aparecer si otra copia todavía lo tiene.';

  @override
  String get legal =>
      'JW Fusion es una herramienta independiente y no oficial, no afiliada ni respaldada por la Watch Tower Bible and Tract Society of Pennsylvania. \"JW Library\" es su marca registrada. Todo se combina en este dispositivo. Nada se sube a internet.';

  @override
  String get legalWindows =>
      'Al abrirse, y cuando eliges \"Buscar actualizaciones\", JW Fusion pregunta a jwfusion.org cuál es la última versión. No se envía nada sobre ti ni sobre tus copias.';

  @override
  String get exploreHeading => 'Mira una copia sin combinarla';

  @override
  String get exploreIntro =>
      'Abre una copia para leer, buscar y guardar sus notas. Nada cambia ni se sube a internet.';

  @override
  String get chooseBackup => 'Elegir una copia';

  @override
  String get readingBackup => 'Leyendo la copia...';

  @override
  String get exploreWrongType => 'Elige una copia .jwlibrary.';

  @override
  String get exploreInvalid => 'Ese archivo no parece una copia de JW Library.';

  @override
  String get exploreGone =>
      'Ese archivo no se pudo abrir. Quizás se movió o se borró.';

  @override
  String get exploreUnreadable =>
      'Esa copia no se pudo leer. Prueba con otro archivo.';

  @override
  String get exploreEmpty => 'Esta copia no tiene notas.';

  @override
  String get changeFile => 'Cambiar archivo';

  @override
  String get searchNotes => 'Busca en tus notas';

  @override
  String get clearSearch => 'Borrar búsqueda';

  @override
  String matchCount(int shown, String total) {
    final intl.NumberFormat shownNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String shownString = shownNumberFormat.format(shown);

    return '$shownString de $total coinciden';
  }

  @override
  String get expandAll => 'Abrir todo';

  @override
  String get collapseAll => 'Cerrar todo';

  @override
  String get noMatches => 'Ninguna nota coincide con tu búsqueda.';

  @override
  String get noPlace => 'Notas sin lugar';

  @override
  String get showMore => 'Ver más';

  @override
  String get showLess => 'Ver menos';

  @override
  String get exportHint =>
      'Guarda las notas que ves arriba en un archivo. Busca primero para guardar solo algunas.';

  @override
  String get exportMarkdown => 'Texto (Markdown)';

  @override
  String get exportCsv => 'Hoja de cálculo (CSV)';

  @override
  String get exportJson => 'Datos (JSON)';

  @override
  String get exportSaved => 'Tus notas se guardaron.';

  @override
  String get exportFailed =>
      'Las notas no se guardaron. Revisa que haya espacio libre o elige otra carpeta, e inténtalo de nuevo.';

  @override
  String get dialogPickMany => 'Elige tus copias de seguridad';

  @override
  String get dialogSave => 'Guarda tu copia combinada';

  @override
  String get dialogSaveNotes => 'Guarda tus notas';
}
