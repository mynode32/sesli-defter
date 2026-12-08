import 'package:flutter/material.dart';
import 'package:sesli_defter/services/voice_service.dart';
import 'package:sesli_defter/state/ledger_controller.dart';
import 'package:sesli_defter/ui/screens/ledger_screen.dart';
import 'package:sesli_defter/ui/screens/people_screen.dart';
import 'package:sesli_defter/ui/screens/summary_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.controller,
    required this.voiceEngine,
  });

  final LedgerController controller;
  final VoiceEngine voiceEngine;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final screens = [
          LedgerScreen(
            controller: widget.controller,
            voiceEngine: widget.voiceEngine,
          ),
          PeopleScreen(controller: widget.controller),
          SummaryScreen(
            controller: widget.controller,
            voiceEngine: widget.voiceEngine,
          ),
        ];

        return Scaffold(
          body: IndexedStack(
            index: _selectedIndex,
            children: screens,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (idx) {
              if (idx != 2) {
                widget.voiceEngine.stopSpeaking();
              }
              setState(() => _selectedIndex = idx);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined, size: 28),
                selectedIcon: Icon(Icons.menu_book_rounded, size: 28),
                label: 'Defter',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_outline_rounded, size: 28),
                selectedIcon: Icon(Icons.people_rounded, size: 28),
                label: 'Kişiler',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_awesome_outlined, size: 28),
                selectedIcon: Icon(Icons.auto_awesome_rounded, size: 28),
                label: 'Aylık Özet',
              ),
            ],
          ),
        );
      },
    );
  }
}
