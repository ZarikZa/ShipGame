import 'dart:io';
import 'dart:math';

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

  Player(this.name, int boardSize, {this.isBot = false}) {
    board = List.generate(boardSize, (_) => List.filled(boardSize, ' '));
    ships = [];
  }

  void placeShipsManually(List<int> shipSizes) {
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
        String startCoord = stdin.readLineSync()?.toUpperCase() ?? '';
        
        print('Выберите направление (H - горизонтально, V - вертикально):');
        String direction = stdin.readLineSync()?.toUpperCase() ?? '';
        
        try {
          int x = startCoord.codeUnitAt(0) - 65;
          int y = int.parse(startCoord.substring(1)) - 1;
          bool horizontal = direction == 'H';
          
          if (_canPlaceShip(x, y, size, horizontal)) {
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
          } else {
            print('Невозможно разместить корабль здесь!');
          }
        } catch (e) {
          print('Неверный формат ввода! Используйте формат: A1 и H/V');
        }
      }
    }
    
    print('\nВсе корабли размещены!');
    print('Ваше итоговое поле:');
    displayBoard(true);
    print('\nНажмите Enter чтобы продолжить...');
    stdin.readLineSync();
  }

  void placeShipsAuto(List<int> shipSizes) {
    Random random = Random();
    
    for (int size in shipSizes) {
      bool placed = false;
      
      while (!placed) {
        int x = random.nextInt(board.length);
        int y = random.nextInt(board.length);
        bool horizontal = random.nextBool();
        
        if (_canPlaceShip(x, y, size, horizontal)) {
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
  }

  bool _canPlaceShip(int x, int y, int size, bool horizontal) {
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

  String attack(int x, int y, Player opponent) {
    if (x < 0 || x >= board.length || y < 0 || y >= board.length) {
      return 'invalid';
    }
    
    if (opponent.board[y][x] == 'X' || opponent.board[y][x] == '•') {
      return 'already';
    }
    
    for (Ship ship in opponent.ships) {
      if (ship.hit(x, y)) {
        opponent.board[y][x] = 'X';
        
        if (ship.isSunk) {
          return 'sunk';
        }
        return 'hit';
      }
    }
    
    opponent.board[y][x] = '•';
    return 'miss';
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

  void initialize() {
    print('=== МОРСКОЙ БОЙ ===');
    
    if (!vsBot) {
      print('Введите имя первого игрока:');
      String name1 = stdin.readLineSync() ?? 'Игрок 1';
      print('Введите имя второго игрока:');
      String name2 = stdin.readLineSync() ?? 'Игрок 2';
      
      player1 = Player(name1, boardSize);
      player2 = Player(name2, boardSize);
      
      player1.placeShipsManually(shipSizes);
      print('\n' * 50);
      player2.placeShipsManually(shipSizes);
    } else {
      print('Введите ваше имя:');
      String name = stdin.readLineSync() ?? 'Игрок';
      
      player1 = Player(name, boardSize);
      player2 = Player('Бот', boardSize, isBot: true);
      
      player1.placeShipsManually(shipSizes);
      print('\nБот размещает корабли...');
      player2.placeShipsAuto(shipSizes);
      print('Бот разместил корабли!');
    }
  }

  bool playerTurn(Player currentPlayer, Player opponent) {
    while (true) {
      print('\n' * 50);
      print('=== Ход игрока: ${currentPlayer.name} ===');
      print('\nВаше поле:');
      currentPlayer.displayBoard(true);
      
      if (!vsBot || currentPlayer.isBot == false) {
        print('\nПоле противника:');
        opponent.displayBoard(false);
      }
      
      int x, y;
      
      if (currentPlayer.isBot) {
        Random random = Random();
        x = random.nextInt(boardSize);
        y = random.nextInt(boardSize);
        
        print('\nБот атакует: ${String.fromCharCode(65 + x)}${y + 1}');
      } else {
        print('\nВведите координаты для атаки (например, A5):');
        String input = stdin.readLineSync()?.toUpperCase() ?? '';
        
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
      
      String result = currentPlayer.attack(x, y, opponent);
      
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

  void play() {
    initialize();
    
    Player currentPlayer = player1;
    Player opponent = player2;
    
    while (true) {
      bool continueTurn = true;
      
      while (continueTurn) {
        if (vsBot && currentPlayer.isBot) {
          continueTurn = playerTurn(currentPlayer, opponent);
        } else {
          continueTurn = playerTurn(currentPlayer, opponent);
        }
        
        if (opponent.allShipsSunk()) {
          print('\n' * 50);
          print('=== ИГРА ОКОНЧЕНА ===');
          print('Победитель: ${currentPlayer.name}');
          return;
        }
        
        if (continueTurn && !currentPlayer.isBot) {
          print('\nНажмите Enter для дополнительного хода...');
          stdin.readLineSync();
        }
      }
      
      if (!vsBot || !currentPlayer.isBot) {
        print('\nНажмите Enter для передачи хода...');
        stdin.readLineSync();
      }
      
      Player temp = currentPlayer;
      currentPlayer = opponent;
      opponent = temp;
    }
  }
}

void main() {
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
    game.play();
    
    print('\nХотите сыграть еще раз? (y/n):');
    String? playAgain = stdin.readLineSync()?.toLowerCase();
    if (playAgain != 'y') {
      break;
    }
  }
  
  print('Спасибо за игру!');
}