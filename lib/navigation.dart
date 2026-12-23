part of 'main.dart';

class MainMenu extends StatefulWidget {
  const MainMenu({super.key});
  @override
  State<MainMenu> createState() => _MainMenuState();
}

class _MainMenuState extends State<MainMenu> {
  int index = 0;
  final visited = {0};
  int resetVersion = 0;

  void select(int next) {
    if (next == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      index = next;
      visited.add(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tabs = [
      _Home(active: index == 0),
      CourseScreen(active: index == 1),
      GamesScreen(key: ValueKey(resetVersion), dictionaryBuilder: (_) => const DictionaryPage()),
      DictionaryPage(active: index == 3),
      ProfileScreen(active: index == 4, onReset: () => setState(() => resetVersion++)),
    ];
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: IndexedStack(
        index: index,
        sizing: StackFit.expand,
        children: [
          for (int i = 0; i < tabs.length; i++)
            TickerMode(
              enabled: index == i,
              child: ExcludeFocus(
                excluding: index != i,
                child: PrimaryScrollController.none(
                  child: visited.contains(i) ? tabs[i] : const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: select,
        height: 72,
        backgroundColor: colors.surfaceContainerLowest,
        indicatorColor: colors.primaryContainer,
        labelPadding: const EdgeInsets.only(top: 4),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: MediaQuery.sizeOf(context).width < 380 ? 11 : 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.primary : colors.onSurfaceVariant,
          );
        }),
        animationDuration: Motion.time(context),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: PopIn(
              const Icon(Icons.home_rounded),
              play: index == 0,
              key: ValueKey(index == 0),
            ),
            label: 'Главная',
          ),
          NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: PopIn(
              const Icon(Icons.route_rounded),
              play: index == 1,
              key: ValueKey(index == 1),
            ),
            label: 'Путь',
          ),
          NavigationDestination(
            icon: Icon(Icons.sports_esports_outlined),
            selectedIcon: PopIn(
              const Icon(Icons.sports_esports_rounded),
              play: index == 2,
              key: ValueKey(index == 2),
            ),
            label: 'Игры',
          ),
          NavigationDestination(
            icon: Icon(Icons.book_outlined),
            selectedIcon: PopIn(
              const Icon(Icons.book_rounded),
              play: index == 3,
              key: ValueKey(index == 3),
            ),
            label: 'Словарь',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: PopIn(
              const Icon(Icons.person_rounded),
              play: index == 4,
              key: ValueKey(index == 4),
            ),
            label: 'Профиль',
          ),
        ],
      ),
    );
  }
}

class PracticeScreen extends StatelessWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Практика'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'По уровням'),
            Tab(text: 'По темам'),
          ],
        ),
      ),
      body: const SafeArea(
        child: PageWidth(
          child: Column(
            children: [
              PracticeTiles(),
              Expanded(
                child: TabBarView(
                  children: [
                    RoundSetup(mode: PracticeMode.levels, embedded: true),
                    TopicGrid(embedded: true),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
