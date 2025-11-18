import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'dart:isolate';
import 'dart:math';

final gameLog = GameLog();
final playerStats = PlayerStats();

class GameLog {
  final String logFile = 'game_log.txt';
  final String gameStatsFile = 'current_game_stats.txt';
  
  Future<void> logAction(String action) async {
    try {
      final file = File(logFile);
      final timestamp = DateTime.now().toString();
      await file.writeAsString('[$timestamp] $action\n', mode: FileMode.append);
    } catch (e) {
      print('Ошибка записи в лог: $e');
    }
  }
  
  Future<void> logError(String player, String action, String error) async {
    await logAction('Игрок $player пытался $action, вызвана ошибка: "$error"');
  }
  
  Future<void> saveGameStats(String stats) async {
    try {
      final file = File(gameStatsFile);
      await file.writeAsString(stats);
    } catch (e) {
      print('Ошибка сохранения статистики игры: $e');
    }
  }
  
  Future<void> clearGameStats() async {
    try {
      final file = File(gameStatsFile);
      if (await file.exists()) {
        await file.writeAsString('');
      }
    } catch (e) {
      print('Ошибка очистки статистики игры: $e');
    }
  }
}

class PlayerStats {
  Future<Map<String, dynamic>> loadPlayerStats(String playerName) async {
    try {
      final file = File('${playerName}_stats.json');
      if (await file.exists()) {
        final contents = await file.readAsString();
        return json.decode(contents);
      }
    } catch (e) {
      print('Ошибка загрузки статистики игрока $playerName: $e');
    }
    return {
      'name': playerName,
      'gamesPlayed': 0,
      'wins': 0,
      'losses': 0
    };
  }
  
  Future<void> savePlayerStats(Map<String, dynamic> stats) async {
    try {
      final file = File('${stats['name']}_stats.json');
      await file.writeAsString(json.encode(stats));
    } catch (e) {
      print('Ошибка сохранения статистики игрока: $e');
    }
  }
}

class Ship {
  String name;
  int size;
  List<List<int>> positions;
  bool isSunk;

  Ship(this.name, this.size)
      : positions = [],
        isSunk = false;

  void addPosition(int x, int y) {
    positions.add([x, y, 0]);
  }

  bool hit(int x, int y) {
    for (var pos in positions) {
      if (pos[0] == x && pos[1] == y && pos[2] == 0) {
        pos[2] = 1;
        _checkIfSunk();
        return true;
      }
    }
    return false;
  }

  void _checkIfSunk() {
    isSunk = positions.every((pos) => pos[2] == 1);
  }
}

class Player {
  String name;
  late List<List<String>> board;
  late List<Ship> ships;
  bool isBot;
  
  int hits = 0;
  int misses = 0;
  Map<String, int> shipStatus = {'intact': 0, 'damaged': 0, 'sunk': 0};

  Player(this.name, int boardSize, {this.isBot = false}) {
    board = List.generate(boardSize, (_) => List.filled(boardSize, ' '));
    ships = [];
  }

  Future<void> placeShipsManually(List<int> shipSizes) async {
    print('\n=== ${name.toUpperCase()} РАЗМЕЩАЕТ КОРАБЛИ ===');
    
    for (int i = 0; i < shipSizes.length; i++) {
      int size = shipSizes[i];
      bool placed = false;
      
      while (!placed) {
        print('\nВаше текущее поле:');
        displayBoard(true);
        print('\nРазмещение корабля размером $size палуб(ы)');
        print('Осталось разместить: ${shipSizes.length - i} кораблей');
        
        print('Введите начальную координату (например, A1):');
        String startCoord = await _readLineAsync();
        startCoord = startCoord.toUpperCase();
        
        print('Выберите направление (H - горизонтально, V - вертикально):');
        String direction = await _readLineAsync();
        direction = direction.toUpperCase();
        
        try {
          int x = startCoord.codeUnitAt(0) - 65;
          int y = int.parse(startCoord.substring(1)) - 1;
          bool horizontal = direction == 'H';
          
          if (await _canPlaceShip(x, y, size, horizontal)) {
            Ship ship = Ship('Корабль $size', size);
            
            for (int j = 0; j < size; j++) {
              int posX = horizontal ? x + j : x;
              int posY = horizontal ? y : y + j;
              
              board[posY][posX] = 'S';
              ship.addPosition(posX, posY);
            }
            
            ships.add(ship);
            placed = true;
            print('Корабль размещен успешно!');
            await gameLog.logAction('Игрок $name разместил корабль размером $size на $startCoord');
          } else {
            print('Невозможно разместить корабль здесь!');
            await gameLog.logError(name, 'разместить корабль на $startCoord', 'Поле уже занято кораблем или рядом с другим кораблем');
          }
        } catch (e) {
          print('Неверный формат ввода! Используйте формат: A1 и H/V');
          await gameLog.logError(name, 'разместить корабль', 'Неверный формат ввода: $startCoord');
        }
      }
    }
    
    shipStatus['intact'] = ships.length;
    
    print('\nВсе корабли размещены!');
    print('Ваше итоговое поле:');
    displayBoard(true);
    print('\nНажмите Enter чтобы продолжить...');
    await _readLineAsync();
  }

  Future<String> _readLineAsync() async {
    return await Future(() => stdin.readLineSync() ?? '');
  }

  Future<bool> _canPlaceShip(int x, int y, int size, bool horizontal) async {
    final receivePort = ReceivePort();
    await Isolate.spawn(_checkShipPlacementIsolate, {
      'sendPort': receivePort.sendPort,
      'x': x,
      'y': y,
      'size': size,
      'horizontal': horizontal,
      'boardSize': board.length,
      'board': board
    });
    
    return await receivePort.first as bool;
  }

  static void _checkShipPlacementIsolate(Map<String, dynamic> message) async {
    final sendPort = message['sendPort'] as SendPort;
    final x = message['x'] as int;
    final y = message['y'] as int;
    final size = message['size'] as int;
    final horizontal = message['horizontal'] as bool;
    final boardSize = message['boardSize'] as int;
    final board = message['board'] as List<List<String>>;
    
    bool canPlace = true;
    
    for (int i = 0; i < size; i++) {
      int posX = horizontal ? x + i : x;
      int posY = horizontal ? y : y + i;
      
      if (posX >= boardSize || posY >= boardSize) {
        canPlace = false;
        break;
      }
      
      for (int dx = -1; dx <= 1; dx++) {
        for (int dy = -1; dy <= 1; dy++) {
          int checkX = posX + dx;
          int checkY = posY + dy;
          
          if (checkX >= 0 && checkX < boardSize && 
              checkY >= 0 && checkY < boardSize) {
            if (board[checkY][checkX] == 'S') {
              canPlace = false;
              break;
            }
          }
        }
        if (!canPlace) break;
      }
      if (!canPlace) break;
    }
    
    sendPort.send(canPlace);
  }

  void placeShipsAuto(List<int> shipSizes) {
    Random random = Random();
    
    for (int size in shipSizes) {
      bool placed = false;
      
      while (!placed) {
        int x = random.nextInt(board.length);
        int y = random.nextInt(board.length);
        bool horizontal = random.nextBool();
        
        if (_canPlaceShipSync(x, y, size, horizontal)) {
          Ship ship = Ship('Корабль $size', size);
          
          for (int i = 0; i < size; i++) {
            int posX = horizontal ? x + i : x;
            int posY = horizontal ? y : y + i;
            
            board[posY][posX] = 'S';
            ship.addPosition(posX, posY);
          }
          
          ships.add(ship);
          placed = true;
        }
      }
    }
    
    shipStatus['intact'] = ships.length;
  }

  bool _canPlaceShipSync(int x, int y, int size, bool horizontal) {
    for (int i = 0; i < size; i++) {
      int posX = horizontal ? x + i : x;
      int posY = horizontal ? y : y + i;
      
      if (posX >= board.length || posY >= board.length) {
        return false;
      }
      
      for (int dx = -1; dx <= 1; dx++) {
        for (int dy = -1; dy <= 1; dy++) {
          int checkX = posX + dx;
          int checkY = posY + dy;
          
          if (checkX >= 0 && checkX < board.length && 
              checkY >= 0 && checkY < board.length) {
            if (board[checkY][checkX] == 'S') {
              return false;
            }
          }
        }
      }
    }
    return true;
  }

  Future<String> attack(int x, int y, Player opponent) async {
    if (x < 0 || x >= board.length || y < 0 || y >= board.length) {
      await gameLog.logError(name, 'атаковать позицию ${String.fromCharCode(65 + x)}${y + 1}', 'Неверные координаты');
      return 'invalid';
    }
    
    if (opponent.board[y][x] == 'X' || opponent.board[y][x] == '•') {
      await gameLog.logError(name, 'атаковать позицию ${String.fromCharCode(65 + x)}${y + 1}', 'Вы уже ходили на данное поле');
      return 'already';
    }
    
    for (Ship ship in opponent.ships) {
      if (ship.hit(x, y)) {
        opponent.board[y][x] = 'X';
        hits++;
        
        await _updateShipStats(opponent);
        
        String result = ship.isSunk ? 'sunk' : 'hit';
        String resultText = ship.isSunk ? 'потоплен' : 'подбит';
        
        await gameLog.logAction('Игрок $name сделал ход на ${String.fromCharCode(65 + x)}${y + 1}, результат: $resultText');
        
        if (ship.isSunk) {
          return 'sunk';
        }
        return 'hit';
      }
    }
    
    opponent.board[y][x] = '•';
    misses++;
    await gameLog.logAction('Игрок $name сделал ход на ${String.fromCharCode(65 + x)}${y + 1}, результат: промах');
    return 'miss';
  }

  Future<void> _updateShipStats(Player player) async {
    int intact = 0;
    int damaged = 0;
    int sunk = 0;
    
    for (var ship in player.ships) {
      int hitCount = ship.positions.where((pos) => pos[2] == 1).length;
      
      if (hitCount == 0) {
        intact++;
      } else if (hitCount < ship.size) {
        damaged++;
      } else {
        sunk++;
      }
    }
    
    player.shipStatus = {
      'intact': intact,
      'damaged': damaged,
      'sunk': sunk
    };
  }

  String getGameStats() {
    return '$name: $hits попаданий, $misses промахов, ${shipStatus['intact']} кораблей целы, ${shipStatus['damaged']} подбито, ${shipStatus['sunk']} потоплено';
  }

  void displayBoard(bool showShips) {
    print('   ${List.generate(board.length, (i) => String.fromCharCode(65 + i)).join(' ')}');
    
    for (int i = 0; i < board.length; i++) {
      String rowNumber = (i + 1).toString().padLeft(2);
      String row = '';
      
      for (int j = 0; j < board.length; j++) {
        String cell = board[i][j];
        
        if (!showShips && cell == 'S') {
          row += ' ';
        } else {
          row += cell;
        }
        
        if (j < board.length - 1) {
          row += ' ';
        }
      }
      
      print('$rowNumber $row');
    }
  }

  bool allShipsSunk() {
    return ships.every((ship) => ship.isSunk);
  }
}

class BattleshipGame {
  late Player player1;
  late Player player2;
  int boardSize;
  bool vsBot;
  List<int> shipSizes = [];

  BattleshipGame(this.boardSize, this.vsBot) {
    _setupShipSizes();
  }

  void _setupShipSizes() {
    if (boardSize == 10) {
      shipSizes = [4, 3, 3, 2, 2, 2, 1, 1, 1, 1];
    } else if (boardSize == 14) {
      shipSizes = [4, 4, 3, 3, 3, 2, 2, 2, 2, 1, 1, 1, 1];
    } else if (boardSize == 8) {
      shipSizes = [3, 3, 2, 2, 1, 1, 1];
    }
  }

  Future<void> initialize() async {
    print('=== МОРСКОЙ БОЙ ===');
    
    if (!vsBot) {
      print('Введите имя первого игрока:');
      String name1 = await _readLineAsync();
      print('Введите имя второго игрока:');
      String name2 = await _readLineAsync();
      
      final stats1 = await playerStats.loadPlayerStats(name1);
      final stats2 = await playerStats.loadPlayerStats(name2);
      
      print('Статистика $name1: ${stats1['gamesPlayed']} игр, ${stats1['wins']} побед, ${stats1['losses']} поражений');
      print('Статистика $name2: ${stats2['gamesPlayed']} игр, ${stats2['wins']} побед, ${stats2['losses']} поражений');
      
      player1 = Player(name1, boardSize);
      player2 = Player(name2, boardSize);
      
      await player1.placeShipsManually(shipSizes);
      print('\n' * 50);
      await player2.placeShipsManually(shipSizes);
    } else {
      print('Введите ваше имя:');
      String name = await _readLineAsync();
      
      final stats = await playerStats.loadPlayerStats(name);
      print('Ваша статистика: ${stats['gamesPlayed']} игр, ${stats['wins']} побед, ${stats['losses']} поражений');
      
      player1 = Player(name, boardSize);
      player2 = Player('Бот', boardSize, isBot: true);
      
      await player1.placeShipsManually(shipSizes);
      print('\nБот размещает корабли...');
      player2.placeShipsAuto(shipSizes);
      print('Бот разместил корабли!');
    }
    
    await _saveGameStats();
  }

  Future<String> _readLineAsync() async {
    return await Future(() => stdin.readLineSync() ?? '');
  }

  Future<void> _saveGameStats() async {
    String stats = '''
Статистика текущей игры:
${player1.getGameStats()}
${player2.getGameStats()}
''';
    await gameLog.saveGameStats(stats);
  }

  Future<bool> playerTurn(Player currentPlayer, Player opponent) async {
    while (true) {
      print('\n' * 50);
      print('=== Ход игрока: ${currentPlayer.name} ===');
      print('\nВаше поле:');

      currentPlayer.displayBoard(true);
      
      if (!vsBot || currentPlayer.isBot == false) {
        print('\nПоле противника:');
        opponent.displayBoard(false);
      }
      
      await _saveGameStats();
      print('\nТекущая статистика:');
      print(player1.getGameStats());
      print(player2.getGameStats());
      
      int x = 0;
      int y =0;
      
      if (currentPlayer.isBot) {
        await for (var move in _generateBotMoves()) {
          x = move[0];
          y = move[1];
          break; 
        }
        
        print('\nБот атакует: ${String.fromCharCode(65 + x)}${y + 1}');
      } else {
        print('\nВведите координаты для атаки (например, A5):');
        String input = await _readLineAsync();
        input = input.toUpperCase();
        
        if (input.length < 2) {
          print('Неверный формат! Попробуйте снова.');
          continue;
        }
        
        try {
          x = input.codeUnitAt(0) - 65;
          y = int.parse(input.substring(1)) - 1;
        } catch (e) {
          print('Неверный формат! Попробуйте снова.');
          continue;
        }
      }
      
      String result = await currentPlayer.attack(x, y, opponent);
      
      switch (result) {
        case 'invalid':
          if (!currentPlayer.isBot) {
            print('Неверные координаты! Попробуйте снова.');
          }
          continue;
        case 'already':
          if (!currentPlayer.isBot) {
            print('Вы уже стреляли в эту клетку! Попробуйте снова.');
          }
          continue;
        case 'hit':
          print('Попадание!');
          if (!currentPlayer.isBot) {
            print('Вы получаете дополнительный ход!');
          }
          return true;
        case 'sunk':
          print('Потоплен корабль!');
          if (!currentPlayer.isBot) {
            print('Вы получаете дополнительный ход!');
          }
          return true;
        case 'miss':
          print('Промах!');
          return false;
      }
    }
  }

  Stream<List<int>> _generateBotMoves() async* {
    Random random = Random();
    
    await Future.delayed(Duration(seconds: 2));
    
    int x = random.nextInt(boardSize);
    int y = random.nextInt(boardSize);
    
    yield [x, y];
  }

  Future<void> play() async {
    await initialize();
    
    Player currentPlayer = player1;
    Player opponent = player2;
    
    while (true) {
      bool continueTurn = true;
      
      while (continueTurn) {
        continueTurn = await playerTurn(currentPlayer, opponent);
        
        if (opponent.allShipsSunk()) {
          print('\n' * 50);
          print('=== ИГРА ОКОНЧЕНА ===');
          print('Победитель: ${currentPlayer.name}');
          
          await _updatePlayerStats(currentPlayer, opponent);
          
          await gameLog.clearGameStats();
          
          return;
        }
        
        if (continueTurn && !currentPlayer.isBot) {
          print('\nНажмите Enter для дополнительного хода...');
          await _readLineAsync();
        }
      }
      
      if (!vsBot || !currentPlayer.isBot) {
        print('\nНажмите Enter для передачи хода...');
        await _readLineAsync();
      }
      
      Player temp = currentPlayer;
      currentPlayer = opponent;
      opponent = temp;
    }
  }

  Future<void> _updatePlayerStats(Player winner, Player loser) async {
    final winnerStats = await playerStats.loadPlayerStats(winner.name);
    final loserStats = await playerStats.loadPlayerStats(loser.name);
    
    winnerStats['gamesPlayed'] = (winnerStats['gamesPlayed'] ?? 0) + 1;
    winnerStats['wins'] = (winnerStats['wins'] ?? 0) + 1;
    
    loserStats['gamesPlayed'] = (loserStats['gamesPlayed'] ?? 0) + 1;
    loserStats['losses'] = (loserStats['losses'] ?? 0) + 1;
    
    await playerStats.savePlayerStats(winnerStats);
    await playerStats.savePlayerStats(loserStats);
    
    print('\nСтатистика обновлена!');
    print('${winner.name}: ${winnerStats['wins']} побед, ${winnerStats['losses']} поражений');
    print('${loser.name}: ${loserStats['wins']} побед, ${loserStats['losses']} поражений');
  }
}

void main() async {
  while (true) {
    print('=== МОРСКОЙ БОЙ ===');
    print('1. Игра против другого игрока');
    print('2. Игра против бота');
    print('3. Выход');
    print('Выберите режим игры (1-3):');
    
    String? choice = stdin.readLineSync();
    
    if (choice == '3') {
      break;
    }
    
    int boardSize;
    while (true) {
      print('\nВыберите размер поля:');
      print('1. 8x8 (7 кораблей)');
      print('2. 10x10 (10 кораблей)');
      print('3. 14x14 (13 кораблей)');
      print('Выберите вариант (1-3):');
      
      String? sizeChoice = stdin.readLineSync();
      
      if (sizeChoice == '1') {
        boardSize = 8;
        break;
      } else if (sizeChoice == '2') {
        boardSize = 10;
        break;
      } else if (sizeChoice == '3') {
        boardSize = 14;
        break;
      } else {
        print('Неверный выбор! Попробуйте снова.');
      }
    }
    
    bool vsBot = choice == '2';
    
    BattleshipGame game = BattleshipGame(boardSize, vsBot);
    await game.play();
    
    print('\nХотите сыграть еще раз? (y/n):');
    String? playAgain = stdin.readLineSync()?.toLowerCase();
    if (playAgain != 'y') {
      break;
    }
  }
  
  print('Спасибо за игру!');
}