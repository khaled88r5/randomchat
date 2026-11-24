enum PromptLanguage { english, arabic }

enum MiniGame { conversationStarter, wouldYouRather, deepQuestion, quickTrivia }

class LocalizedPrompt {
  final String english;
  final String arabic;

  const LocalizedPrompt({required this.english, required this.arabic});

  String textFor(PromptLanguage language) =>
      language == PromptLanguage.arabic ? arabic : english;
}

class MiniGamePromptBank {
  static const Map<MiniGame, List<LocalizedPrompt>> shared = {
    MiniGame.conversationStarter: [
      LocalizedPrompt(
        english: 'What is a movie you can watch again and again?',
        arabic: 'إيه فيلم ممكن تتفرج عليه كل مرة كأنها أول مرة؟',
      ),
      LocalizedPrompt(
        english: 'Where would you travel right now?',
        arabic: 'لو هتسافر دلوقتي، تحب تروح فين؟',
      ),
    ],
    MiniGame.wouldYouRather: [
      LocalizedPrompt(
        english: 'Would you rather fly or be invisible?',
        arabic: 'تفضّل تطير ولا تبقى غير مرئي؟',
      ),
      LocalizedPrompt(
        english: 'Would you rather have free food or free trips for life?',
        arabic: 'تختار أكل مجاني طول العمر ولا سفر مجاني؟',
      ),
    ],
    MiniGame.deepQuestion: [
      LocalizedPrompt(
        english: 'What moment changed how you see life?',
        arabic: 'إيه اللحظة اللي غيّرت نظرتك للحياة؟',
      ),
      LocalizedPrompt(
        english: 'What do you value most in a friend?',
        arabic: 'إيه أكتر حاجة بتقدّرها في الصديق؟',
      ),
    ],
    MiniGame.quickTrivia: [
      LocalizedPrompt(
        english: 'Which planet has the most known moons?',
        arabic: 'أي كوكب له أكبر عدد من الأقمار المعروفة؟',
      ),
      LocalizedPrompt(
        english: 'Which animal has three hearts?',
        arabic: 'إيه الحيوان اللي عنده ٣ قلوب؟',
      ),
    ],
  };

  static const Map<MiniGame, List<LocalizedPrompt>> _englishSpecific = {
    MiniGame.conversationStarter: [
      LocalizedPrompt(
        english: 'What is your ideal slow Sunday?',
        arabic: 'ما هو يوم الأحد الهادئ المثالي بالنسبة لك؟',
      ),
      LocalizedPrompt(
        english: 'What skill would you like to learn just for fun?',
        arabic: 'إيه مهارة تحب تتعلمها لمجرد المتعة؟',
      ),
      LocalizedPrompt(
        english: 'What small thing are you looking forward to?',
        arabic: 'إيه حاجة بسيطة مستنيها ومتحمس لها؟',
      ),
    ],
    MiniGame.wouldYouRather: [
      LocalizedPrompt(
        english: 'A quiet cabin or a weekend in a new city?',
        arabic: 'كوخ هادئ أم عطلة نهاية أسبوع في مدينة جديدة؟',
      ),
      LocalizedPrompt(
        english: 'Explore the ocean or travel to space?',
        arabic: 'تستكشف أعماق البحر ولا تسافر للفضاء؟',
      ),
      LocalizedPrompt(
        english: 'Give up music or movies for a year?',
        arabic: 'تستغنى عن الأغاني ولا الأفلام لمدة سنة؟',
      ),
    ],
    MiniGame.deepQuestion: [
      LocalizedPrompt(
        english: 'What small habit makes your day better?',
        arabic: 'ما العادة الصغيرة التي تجعل يومك أفضل؟',
      ),
      LocalizedPrompt(
        english: 'What is something you wish people asked you more often?',
        arabic: 'إيه سؤال تتمنى الناس تسألهولك أكتر؟',
      ),
      LocalizedPrompt(
        english: 'When do you feel most like yourself?',
        arabic: 'إمتى بتحس إنك على طبيعتك أكتر؟',
      ),
    ],
    MiniGame.quickTrivia: [
      LocalizedPrompt(
        english: 'What is the largest desert in the world?',
        arabic: 'ما أكبر صحراء في العالم؟',
      ),
      LocalizedPrompt(
        english: 'Which bird can fly backwards?',
        arabic: 'إيه الطائر اللي يقدر يطير للخلف؟',
      ),
      LocalizedPrompt(
        english: 'Which country has the most islands?',
        arabic: 'إيه الدولة اللي فيها أكبر عدد من الجزر؟',
      ),
    ],
  };

  static const Map<MiniGame, List<LocalizedPrompt>> _arabicSpecific = {
    MiniGame.conversationStarter: [
      LocalizedPrompt(
        english: 'What food could you eat every week and never get bored?',
        arabic: 'إيه أكلة ممكن تاكلها كل أسبوع وماتزهقش منها؟',
      ),
      LocalizedPrompt(
        english: 'What place in your city do you enjoy visiting?',
        arabic: 'إيه مكان في مدينتك بتحب تروحه؟',
      ),
      LocalizedPrompt(
        english: 'Which song brings back a happy memory?',
        arabic: 'إيه أغنية بترجعلك ذكرى حلوة؟',
      ),
    ],
    MiniGame.wouldYouRather: [
      LocalizedPrompt(
        english: 'A whole day without your phone or without coffee?',
        arabic: 'يوم كامل من غير موبايل ولا من غير قهوة؟',
      ),
      LocalizedPrompt(
        english: 'A day by the sea or a day somewhere green?',
        arabic: 'يوم على البحر ولا يوم في مكان أخضر؟',
      ),
      LocalizedPrompt(
        english: 'Live abroad for a year or stay near your friends?',
        arabic: 'تعيش سنة بره ولا تفضل قريب من أصحابك؟',
      ),
    ],
    MiniGame.deepQuestion: [
      LocalizedPrompt(
        english: 'What is something simple that always cheers you up?',
        arabic: 'إيه حاجة بسيطة بتبسطك دايمًا؟',
      ),
      LocalizedPrompt(
        english: 'What is something you are proud of but rarely mention?',
        arabic: 'إيه حاجة فخور بيها بس نادرًا ما بتتكلم عنها؟',
      ),
      LocalizedPrompt(
        english: 'Who has had a positive influence on your life?',
        arabic: 'مين كان له تأثير حلو في حياتك؟',
      ),
    ],
    MiniGame.quickTrivia: [
      LocalizedPrompt(
        english: 'Which sea creature has blue blood?',
        arabic: 'إيه الكائن البحري اللي دمه أزرق؟',
      ),
      LocalizedPrompt(
        english: 'Which planet is known for its rings?',
        arabic: 'إيه الكوكب المعروف بحلقاته؟',
      ),
      LocalizedPrompt(
        english: 'Which animal is the tallest in the world?',
        arabic: 'إيه أطول حيوان في العالم؟',
      ),
    ],
  };

  static List<LocalizedPrompt> questionsFor({
    required MiniGame game,
    required PromptLanguage language,
  }) {
    final Map<MiniGame, List<LocalizedPrompt>> languageSpecific =
        language == PromptLanguage.arabic ? _arabicSpecific : _englishSpecific;
    return [...shared[game]!, ...languageSpecific[game]!];
  }
}

class MiniGamePromptSelector {
  final Map<MiniGame, Set<LocalizedPrompt>> _usedPromptsByGame = {};

  LocalizedPrompt next({
    required MiniGame game,
    required PromptLanguage language,
  }) {
    final List<LocalizedPrompt> prompts = MiniGamePromptBank.questionsFor(
      game: game,
      language: language,
    );
    final Set<LocalizedPrompt> usedPrompts = _usedPromptsByGame.putIfAbsent(
      game,
      () => <LocalizedPrompt>{},
    );
    List<LocalizedPrompt> available = prompts
        .where((prompt) => !usedPrompts.contains(prompt))
        .toList();
    if (available.isEmpty) {
      usedPrompts.clear();
      available = prompts;
    }
    available.shuffle();
    final LocalizedPrompt prompt = available.first;
    usedPrompts.add(prompt);
    return prompt;
  }
}
