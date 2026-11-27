/// Interface texts of the vocal exercises panel (PT-BR), kept in one place
/// so they can be translated later. Exercise content lives in
/// assets/vocal/vocal_exercises.json.
abstract final class VocalStrings {
  static const title = 'Exercícios vocais';
  static const disclaimer =
      'Exercícios gerais de técnica vocal. Não substituem um professor de '
      'canto ou fonoaudiólogo. Se sentir dor, pare.';
  static const openPanel = 'Abrir exercícios vocais';
  static const routines = 'Rotinas prontas';
  static const exercises = 'Exercícios';
  static const search = 'Procurar exercício';
  static const allCategories = 'Todas';
  static const allLevels = 'Todos os níveis';
  static const anyDuration = 'Qualquer duração';
  static const upTo1Min = 'Até 1 min';
  static const upTo2Min = 'Até 2 min';
  static const noResults = 'Nenhum exercício com esses filtros.';
  static const loadError =
      'Não foi possível carregar os exercícios. Tente novamente.';
  static const objective = 'Objetivo';
  static const steps = 'Passo a passo';
  static const melodicPattern = 'Padrão melódico';
  static const commonMistakes = 'Erros comuns';
  static const tips = 'Dicas';
  static const stopIf = 'Pare se…';
  static const repetitions = 'Repetições';
  static const listenMelody = 'Ouvir a melodia';
  static const markDone = 'Marcar como feito';
  static const markedDone = 'Registrado no seu histórico ✅';
  static const copyLink = 'Copiar link com tempo';
  static const linkCopied = 'Link copiado.';
  static const referenceVideos = 'Vídeos de referência';
  static const noInternetHint = 'O vídeo precisa de internet.';
  // The ▶ is an icon on the button (as text, Android drew an orange emoji).
  static String goToVideo(String time) => 'Ir para o vídeo · $time';
  static String goToVideoSemantics(String spoken) =>
      'Abrir o vídeo de demonstração no player do Transpono em $spoken';
  static String startsAt(String time) => 'O exercício começa em $time';
  static const timerStart = 'Iniciar';
  static const timerPause = 'Pausar';
  static const timerReset = 'Zerar';
  static String reps(int n) => '$n ${n == 1 ? 'repetição' : 'repetições'}';
  static const addRep = 'Mais uma repetição';
  static const routineStart = 'Iniciar rotina';
  static const routinePause = 'Pausar';
  static const routineResume = 'Continuar';
  static const routineNext = 'Próximo';
  static const routinePrevious = 'Anterior';
  static const routineDone = 'Rotina concluída ✅';
  static String stepOf(int i, int n) => 'Passo $i de $n';
  static const streak = 'Dias seguidos';
  static const weekMinutes = 'Minutos nesta semana';
  static String minutes(int m) => '$m min';
  static const levelNames = <String, String>{
    'iniciante': 'Iniciante',
    'intermediario': 'Intermediário',
    'avancado': 'Avançado',
  };
  static const categoryNames = <String, String>{
    'respiracao': 'Respiração',
    'aquecimento_suave': 'Aquecimento suave',
    'ressonancia': 'Ressonância',
    'extensao': 'Extensão e passagem',
    'agilidade': 'Agilidade e afinação',
    'articulacao': 'Articulação e dicção',
    'desaquecimento': 'Desaquecimento',
  };
}
