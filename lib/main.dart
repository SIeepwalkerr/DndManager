import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ============================================================================
// MODELS
// ============================================================================

class Character {
  String id;
  String name;
  String characterClass;
  String race;
  int level;
  int maxHp;
  int currentHp;
  int armorClass;
  int initiative;
  Map<String, int> stats;
  List<String> notes;

  Character({
    required this.id,
    required this.name,
    required this.characterClass,
    required this.race,
    required this.level,
    required this.maxHp,
    required this.currentHp,
    required this.armorClass,
    required this.initiative,
    required this.stats,
    required this.notes,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'characterClass': characterClass,
        'race': race,
        'level': level,
        'maxHp': maxHp,
        'currentHp': currentHp,
        'armorClass': armorClass,
        'initiative': initiative,
        'stats': stats,
        'notes': notes,
      };

  factory Character.fromJson(Map<String, dynamic> json) => Character(
        id: json['id'],
        name: json['name'],
        characterClass: json['characterClass'],
        race: json['race'],
        level: json['level'],
        maxHp: json['maxHp'],
        currentHp: json['currentHp'],
        armorClass: json['armorClass'],
        initiative: json['initiative'],
        stats: Map<String, int>.from(json['stats']),
        notes: List<String>.from(json['notes']),
      );
}

class DiceRoll {
  final int sides;
  final int result;
  final DateTime timestamp;

  DiceRoll(this.sides, this.result, this.timestamp);
}

// ============================================================================
// SERVICES
// ============================================================================

class DiceService {
  final Random _random = Random();

  int roll(int sides) {
    return _random.nextInt(sides) + 1;
  }

  List<int> rollMultiple(int sides, int count) {
    return List.generate(count, (_) => roll(sides));
  }

  int rollWithAdvantage(int sides) {
    final roll1 = roll(sides);
    final roll2 = roll(sides);
    return roll1 > roll2 ? roll1 : roll2;
  }

  int rollWithDisadvantage(int sides) {
    final roll1 = roll(sides);
    final roll2 = roll(sides);
    return roll1 < roll2 ? roll1 : roll2;
  }
}

class StorageService {
  static const String _charactersKey = 'dnd_characters';
  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  Future<void> saveCharacters(List<Character> characters) async {
    final jsonList = characters.map((c) => c.toJson()).toList();
    await _prefs?.setString(_charactersKey, jsonEncode(jsonList));
  }

  List<Character> loadCharacters() {
    final jsonString = _prefs?.getString(_charactersKey);
    if (jsonString == null) return [];

    final jsonList = jsonDecode(jsonString) as List;
    return jsonList.map((json) => Character.fromJson(json)).toList();
  }
}

class CharacterRepository {
  final StorageService _storage;
  List<Character> _characters = [];

  CharacterRepository(this._storage) {
    _characters = _storage.loadCharacters();
  }

  List<Character> getAllCharacters() => List.unmodifiable(_characters);

  Character? getCharacterById(String id) {
    try {
      return _characters.firstWhere((c) => c.id == id);
    } catch (e) {
      return null;
    }
  }

  Future<void> addCharacter(Character character) async {
    _characters.add(character);
    await _storage.saveCharacters(_characters);
  }

  Future<void> updateCharacter(Character character) async {
    final index = _characters.indexWhere((c) => c.id == character.id);
    if (index != -1) {
      _characters[index] = character;
      await _storage.saveCharacters(_characters);
    }
  }

  Future<void> deleteCharacter(String id) async {
    _characters.removeWhere((c) => c.id == id);
    await _storage.saveCharacters(_characters);
  }
}

// ============================================================================
// STATE MANAGEMENT
// ============================================================================

class AppState extends ChangeNotifier {
  final CharacterRepository _repository;
  final DiceService _diceService;

  List<DiceRoll> _recentRolls = [];
  String? _selectedCharacterId;

  AppState(this._repository, this._diceService);

  List<Character> get characters => _repository.getAllCharacters();
  List<DiceRoll> get recentRolls => List.unmodifiable(_recentRolls);
  Character? get selectedCharacter => _selectedCharacterId != null
      ? _repository.getCharacterById(_selectedCharacterId!)
      : null;

  void selectCharacter(String? id) {
    _selectedCharacterId = id;
    notifyListeners();
  }

  Future<void> addCharacter(Character character) async {
    await _repository.addCharacter(character);
    notifyListeners();
  }

  Future<void> updateCharacter(Character character) async {
    await _repository.updateCharacter(character);
    notifyListeners();
  }

  Future<void> deleteCharacter(String id) async {
    await _repository.deleteCharacter(id);
    if (_selectedCharacterId == id) {
      _selectedCharacterId = null;
    }
    notifyListeners();
  }

  void rollDice(int sides) {
    final result = _diceService.roll(sides);
    _recentRolls.insert(0, DiceRoll(sides, result, DateTime.now()));
    if (_recentRolls.length > 20) {
      _recentRolls = _recentRolls.sublist(0, 20);
    }
    notifyListeners();
  }

  void clearRollHistory() {
    _recentRolls.clear();
    notifyListeners();
  }

  Future<void> updateCharacterHp(String id, int newHp) async {
    final character = _repository.getCharacterById(id);
    if (character != null) {
      character.currentHp = newHp.clamp(0, character.maxHp);
      await _repository.updateCharacter(character);
      notifyListeners();
    }
  }
}

// ============================================================================
// DEPENDENCY INJECTION SETUP
// ============================================================================

final getIt = GetIt.instance;

Future<void> setupDependencies() async {
  // Сервисы
  getIt.registerSingleton<DiceService>(DiceService());

  final storageService = StorageService();
  await storageService.init();
  getIt.registerSingleton<StorageService>(storageService);

  // Репозитории
  getIt.registerLazySingleton<CharacterRepository>(
    () => CharacterRepository(getIt<StorageService>()),
  );

  // State
  getIt.registerLazySingleton<AppState>(
    () => AppState(getIt<CharacterRepository>(), getIt<DiceService>()),
  );
}

// ============================================================================
// MAIN APP
// ============================================================================

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await setupDependencies();
  runApp(const DnDPartyApp());
}

class DnDPartyApp extends StatelessWidget {
  const DnDPartyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'D&D Party Manager',
      theme: ThemeData(
        primarySwatch: Colors.deepPurple,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF1a1a2e),
        cardTheme: CardThemeData(
          color: const Color(0xFF16213e),
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      home: const HomePage(),
    );
  }
}

// ============================================================================
// HOME PAGE
// ============================================================================

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;
  final appState = getIt<AppState>();

  @override
  void initState() {
    super.initState();
    appState.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    appState.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      CharactersScreen(), // будет rebuild при изменении состояния!
      DiceRollerScreen(),
      CombatTrackerScreen(),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('D&D Party Manager'), elevation: 0),
      body: screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Персонажи'),
          BottomNavigationBarItem(icon: Icon(Icons.casino), label: 'Кости'),
          BottomNavigationBarItem(icon: Icon(Icons.shield), label: 'Бой'),
        ],
      ),
    );
  }
}

// ============================================================================
// CHARACTERS SCREEN
// ============================================================================

class CharactersScreen extends StatelessWidget {
  const CharactersScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final appState = getIt<AppState>();
    final characters = appState.characters;

    return Scaffold(
      body: characters.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.person_off, size: 80, color: Colors.grey[600]),
                  const SizedBox(height: 16),
                  Text(
                    'Нет персонажей',
                    style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Создайте первого персонажа',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: characters.length,
              itemBuilder: (context, index) {
                final character = characters[index];
                return CharacterCard(character: character);
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddCharacterDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  void _showAddCharacterDialog(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddCharacterScreen()),
    );
  }
}

class CharacterCard extends StatelessWidget {
  final Character character;

  const CharacterCard({Key? key, required this.character}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final hpPercent = character.currentHp / character.maxHp;
    final hpColor = hpPercent > 0.5
        ? Colors.green
        : hpPercent > 0.25
            ? Colors.orange
            : Colors.red;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => _showCharacterDetails(context),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.deepPurple,
                    child: Text(
                      character.name[0].toUpperCase(),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          character.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${character.race} ${character.characterClass} • Ур. ${character.level}',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.deepPurple.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'AC ${character.armorClass}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Здоровье',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              '${character.currentHp}',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: hpColor,
                              ),
                            ),
                            Text(
                              ' / ${character.maxHp}',
                              style: const TextStyle(
                                fontSize: 18,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: hpPercent,
                          backgroundColor: Colors.grey[800],
                          color: hpColor,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    children: [
                      IconButton(
                        onPressed: () => _modifyHp(context, 1),
                        icon: const Icon(Icons.add_circle),
                        color: Colors.green,
                        iconSize: 32,
                      ),
                      IconButton(
                        onPressed: () => _modifyHp(context, -1),
                        icon: const Icon(Icons.remove_circle),
                        color: Colors.red,
                        iconSize: 32,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _modifyHp(BuildContext context, int change) {
    final appState = getIt<AppState>();
    final newHp = character.currentHp + change;
    appState.updateCharacterHp(character.id, newHp);
  }

  void _showCharacterDetails(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CharacterDetailScreen(character: character),
      ),
    );
  }
}

// ============================================================================
// ADD CHARACTER SCREEN
// ============================================================================

class AddCharacterScreen extends StatefulWidget {
  const AddCharacterScreen({Key? key}) : super(key: key);

  @override
  State<AddCharacterScreen> createState() => _AddCharacterScreenState();
}

class _AddCharacterScreenState extends State<AddCharacterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  String _selectedClass = 'Воин';
  String _selectedRace = 'Человек';
  int _level = 1;
  int _maxHp = 10;
  int _ac = 10;

  final classes = [
    'Воин',
    'Маг',
    'Плут',
    'Жрец',
    'Варвар',
    'Бард',
    'Друид',
    'Паладин',
    'Следопыт',
    'Колдун',
    'Монах',
    'Чародей',
  ];

  final races = [
    'Человек',
    'Эльф',
    'Дварф',
    'Полурослик',
    'Драконорожденный',
    'Гном',
    'Полуэльф',
    'Полуорк',
    'Тифлинг',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Новый персонаж')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Имя персонажа',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Введите имя';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedClass,
              decoration: const InputDecoration(
                labelText: 'Класс',
                border: OutlineInputBorder(),
              ),
              items: classes.map((c) {
                return DropdownMenuItem(value: c, child: Text(c));
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedClass = value!);
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedRace,
              decoration: const InputDecoration(
                labelText: 'Раса',
                border: OutlineInputBorder(),
              ),
              items: races.map((r) {
                return DropdownMenuItem(value: r, child: Text(r));
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedRace = value!);
              },
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: _level.toString(),
                    decoration: const InputDecoration(
                      labelText: 'Уровень',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (value) {
                      _level = int.tryParse(value) ?? 1;
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextFormField(
                    initialValue: _maxHp.toString(),
                    decoration: const InputDecoration(
                      labelText: 'HP',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (value) {
                      _maxHp = int.tryParse(value) ?? 10;
                    },
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextFormField(
                    initialValue: _ac.toString(),
                    decoration: const InputDecoration(
                      labelText: 'AC',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (value) {
                      _ac = int.tryParse(value) ?? 10;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _saveCharacter,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(16),
                textStyle: const TextStyle(fontSize: 18),
              ),
              child: const Text('Создать персонажа'),
            ),
          ],
        ),
      ),
    );
  }

  void _saveCharacter() {
    if (_formKey.currentState!.validate()) {
      final character = Character(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: _nameController.text,
        characterClass: _selectedClass,
        race: _selectedRace,
        level: _level,
        maxHp: _maxHp,
        currentHp: _maxHp,
        armorClass: _ac,
        initiative: 0,
        stats: {
          'STR': 10,
          'DEX': 10,
          'CON': 10,
          'INT': 10,
          'WIS': 10,
          'CHA': 10,
        },
        notes: [],
      );

      getIt<AppState>().addCharacter(character);
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }
}

// ============================================================================
// CHARACTER DETAIL SCREEN
// ============================================================================

class CharacterDetailScreen extends StatelessWidget {
  final Character character;

  const CharacterDetailScreen({Key? key, required this.character})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(character.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () => _deleteCharacter(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Характеристики',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: character.stats.entries.map((entry) {
                      final modifier = ((entry.value - 10) / 2).floor();
                      final modifierStr =
                          modifier >= 0 ? '+$modifier' : '$modifier';
                      return Container(
                        width: 100,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.deepPurple.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            Text(
                              entry.key,
                              style: TextStyle(
                                color: Colors.grey[400],
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              '${entry.value}',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              modifierStr,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.green,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Заметки',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  if (character.notes.isEmpty)
                    const Text(
                      'Заметок пока нет',
                      style: TextStyle(color: Colors.grey),
                    )
                  else
                    ...character.notes.map(
                      (note) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('• $note'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _deleteCharacter(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Удалить персонажа?'),
        content: Text('Вы уверены, что хотите удалить ${character.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () {
              getIt<AppState>().deleteCharacter(character.id);
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('Удалить', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DICE ROLLER SCREEN
// ============================================================================

class DiceRollerScreen extends StatelessWidget {
  const DiceRollerScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final appState = getIt<AppState>();
    final diceTypes = [4, 6, 8, 10, 12, 20, 100];

    return Column(
      children: [
        Expanded(
          child: appState.recentRolls.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.casino, size: 80, color: Colors.grey[600]),
                      const SizedBox(height: 16),
                      Text(
                        'Бросьте кости',
                        style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: appState.recentRolls.length,
                  itemBuilder: (context, index) {
                    final roll = appState.recentRolls[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.deepPurple,
                          child: Text(
                            'd${roll.sides}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        title: Text(
                          'Результат: ${roll.result}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        trailing: Text(
                          _formatTime(roll.timestamp),
                          style: TextStyle(color: Colors.grey[400]),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF16213e),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Column(
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: diceTypes.map((sides) {
                  return ElevatedButton(
                    onPressed: () => appState.rollDice(sides),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(20),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'd$sides',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (appState.recentRolls.isNotEmpty) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: appState.clearRollHistory,
                  child: const Text('Очистить историю'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inSeconds < 60) return 'только что';
    if (diff.inMinutes < 60) return '${diff.inMinutes} мин назад';
    return '${diff.inHours} ч назад';
  }
}

// ============================================================================
// COMBAT TRACKER SCREEN
// ============================================================================

class CombatTrackerScreen extends StatefulWidget {
  const CombatTrackerScreen({Key? key}) : super(key: key);

  @override
  State<CombatTrackerScreen> createState() => _CombatTrackerScreenState();
}

class _CombatTrackerScreenState extends State<CombatTrackerScreen> {
  List<Character> _combatOrder = [];
  int _currentTurn = 0;

  @override
  void initState() {
    super.initState();
    _initCombat();
  }

  void _initCombat() {
    final appState = getIt<AppState>();
    _combatOrder = List.from(appState.characters);
    _rollInitiative();
  }

  void _rollInitiative() {
    final diceService = getIt<DiceService>();
    for (var character in _combatOrder) {
      character.initiative = diceService.roll(20);
    }
    _combatOrder.sort((a, b) => b.initiative.compareTo(a.initiative));
    setState(() {});
  }

  void _nextTurn() {
    setState(() {
      _currentTurn = (_currentTurn + 1) % _combatOrder.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_combatOrder.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.shield, size: 80, color: Colors.grey[600]),
            const SizedBox(height: 16),
            Text(
              'Нет персонажей для боя',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: Colors.deepPurple.withOpacity(0.3),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ElevatedButton.icon(
                onPressed: _rollInitiative,
                icon: const Icon(Icons.refresh),
                label: const Text('Инициатива'),
              ),
              ElevatedButton.icon(
                onPressed: _nextTurn,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Следующий ход'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _combatOrder.length,
            itemBuilder: (context, index) {
              final character = _combatOrder[index];
              final isCurrentTurn = index == _currentTurn;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                color:
                    isCurrentTurn ? Colors.deepPurple.withOpacity(0.5) : null,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        isCurrentTurn ? Colors.deepPurple : Colors.grey[700],
                    child: Text(
                      '${character.initiative}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(
                    character.name,
                    style: TextStyle(
                      fontWeight:
                          isCurrentTurn ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    'HP: ${character.currentHp}/${character.maxHp} • AC: ${character.armorClass}',
                  ),
                  trailing: isCurrentTurn
                      ? const Icon(Icons.arrow_forward, color: Colors.white)
                      : null,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
