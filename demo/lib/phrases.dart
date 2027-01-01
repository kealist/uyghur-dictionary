import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'copy.dart';
import 'main.dart';
import 'practice.dart';

/// Things a traveller says, by where they are said, with the Uyghur that the dictionary
/// makes for them. A test keeps the two the same.
const phrases = {
  'Meeting people': [
    ('Good morning', 'خەيرلىك ئەتىگەن'),
    ('How are you', 'ياخشىمۇسىز'),
    ('I am fine', 'ياخشى تۇرۇۋاتىمەن'),
    ('What is your name', 'ئىسمىڭىز نېمە'),
    ('Nice to meet you', 'تونۇشقىنىمدىن خۇشالمەن'),
    ('Where are you from', 'سىز قەيەرلىك'),
    ('I am from America', 'ئامېرىكىدىنمەن'),
    ('Do you have children', 'بالىڭىز بارمۇ'),
    ('See you tomorrow', 'ئەتە كۆرۈشەيلى'),
    ('Goodbye', 'خەير-خوش'),
    ('Have a good trip', 'ئاق يول بولسۇن'),
    ('This is my first time here', 'بۇ يەرگە بىرىنچى قېتىم كېلىشىم'),
  ],
  'Understanding': [
    ('I do not understand', 'چۈشەنمەيمەن'),
    ('Please speak slowly', 'ئاستا سۆزلەڭ'),
    ('Do you speak English', 'ئىنگلىزچە بىلەمسىز'),
    ('I speak a little Uyghur', 'ئازراق ئۇيغۇرچە سۆزلەيمەن'),
    ('I am learning Uyghur', 'ئۇيغۇرچە ئۆگىنىۋاتىمەن'),
    ('How do you say this in Uyghur', 'بۇنى ئۇيغۇرچە قانداق دەيسىز'),
    ('What is this called', 'بۇ نېمە دەپ ئاتىلىدۇ'),
    ('Please write it down', 'يېزىپ بېرىڭ'),
    ('Thank you', 'رەھمەت سىزگە'),
    ('I am sorry', 'كەچۈرۈڭ'),
    ('Please say it again', 'يەنە بىر قېتىم دەڭ'),
    (
      'Does anyone speak English here',
      'بۇ يەردە ئىنگلىزچە بىلىدىغان ئادەم بارمۇ'
    ),
  ],
  'Getting around': [
    ('Where is the bus stop', 'ئاپتوبۇس بېكىتى قەيەردە'),
    ('Where is the toilet', 'ھاجەتخانا قەيەردە'),
    ('How do I get to the station', 'بېكەتكە قانداق بارىمەن'),
    ('Is it far from here', 'بۇ يەردىن يىراقمۇ'),
    ('Take me to this address', 'مېنى بۇ ئادرېسقا ئاپىرىڭ'),
    ('Can you show me on the map', 'ماڭا خەرىتىدە كۆرسىتەلەمسىز'),
    ('Please turn left', 'سولغا قايرىلىڭ'),
    ('Please go straight', 'ئۇدۇل مېڭىڭ'),
    ('Please stop here', 'بۇ يەردە توختاڭ'),
    ('I am lost', 'ئېزىپ قالدىم'),
    ('Can you call a taxi for me', 'ماڭا تاكسى چاقىرىپ بېرەلەمسىز'),
  ],
  'Bus and train': [
    ('Two tickets to Kashgar please', 'ماڭا قەشقەرگە ئىككى بېلەت بېرىڭ'),
    ('How much is a ticket', 'بېلەت قانچە پۇل'),
    ('What time does the train leave', 'پويىز سائەت قانچىدە كېتىدۇ'),
    ('When does the next bus leave', 'كېيىنكى ئاپتوبۇس قاچان كېتىدۇ'),
    ('Which bus goes to the airport', 'قايسى ئاپتوبۇس ئايرودرومغا بارىدۇ'),
    ('Does this bus go to the station', 'بۇ ئاپتوبۇس بېكەتكە بارامدۇ'),
    ('Get off at the next stop', 'كېيىنكى بېكەتتە چۈشۈڭ'),
    ('I missed the bus', 'ئاپتوبۇسقا ئۈلگۈرەلمەي قالدىم'),
  ],
  'Food and drink': [
    ('A table for two please', 'ماڭا ئىككى كىشىلىك ئۈستەل بېرىڭ'),
    ('Can I have the menu please', 'تاماق تىزىملىكىنى بېرەمسىز'),
    ('Two cups of tea please', 'ماڭا ئىككى پىيالە چاي بېرىڭ'),
    ('I will have the soup', 'شورپىنى ئالىمەن'),
    ('Without sugar please', 'ماڭا شېكەرسىز بېرىڭ'),
    ('I do not eat meat', 'گۆش يېمەيمەن'),
    ('Is there meat in this', 'بۇنىڭدا گۆش بارمۇ'),
    ('This is delicious', 'بۇ مەززىلىك'),
    ('The food was very good', 'تاماق بەك ياخشى ئىدى'),
    ('The bill please', 'ماڭا ھېساباتنى بېرىڭ'),
  ],
  'Shopping': [
    ('How much is this', 'بۇ قانچە پۇل'),
    ('This is too expensive', 'بۇ بەك قىممەت'),
    ('Do you have a bigger one', 'چوڭرىقى بارمۇ'),
    ('Can I try it on', 'كىيىپ كۆرەلەمدىمەن'),
    ('It fits me', 'ماڭا ماس كېلىدۇ'),
    ('I am just looking', 'پەقەت قاراۋاتىمەن'),
    ('I will take it', 'ئۇنى ئالىمەن'),
    ('Can I pay by card', 'كارت بىلەن تۆلىيەلەمدىمەن'),
    ('Where can I change money', 'قەيەردە پۇل ئالماشتۇرالايمەن'),
    ('I want to return this', 'بۇنى قايتۇرۇشنى خالايمەن'),
  ],
  'Hotel': [
    ('A room for two nights please', 'ماڭا ئىككى كېچىلىك ياتاق بېرىڭ'),
    ('I have a reservation', 'زاكازىم بار'),
    ('How much is one night', 'بىر كېچە قانچە پۇل'),
    ('I will stay for three nights', 'ئۈچ كېچە تۇرىمەن'),
    ('Can I see the room', 'ئۆينى كۆرەلەمدىمەن'),
    ('Is there wifi here', 'بۇ يەردە سىمسىز تور بارمۇ'),
    ('Please clean the room', 'ئۆينى تازىلاڭ'),
    ('The key does not work', 'ئاچقۇچ ئىشلىمەيدۇ'),
    ('Wake me at seven', 'مېنى سائەت يەتتىدە ئويغىتىڭ'),
    ('Do you have a room for two people', 'ئىككى كىشىلىك ياتىقىڭىز بارمۇ'),
    ('What time is breakfast', 'ناشتا سائەت قانچىدە'),
    ('What is the wifi password', 'سىمسىز تورنىڭ پارولى نېمە'),
    ('There is no hot water', 'ئىسسىق سۇ يوق'),
  ],
  'Health and help': [
    ('Please help me', 'ياردەم قىلىڭ'),
    ('Call a doctor', 'دوختۇر چاقىرىڭ'),
    ('Call an ambulance', 'قۇتقۇزۇش ماشىنىسى چاقىرىڭ'),
    ('Call the police', 'ساقچى چاقىرىڭ'),
    ('Take me to the hospital', 'مېنى دوختۇرخانىغا ئاپىرىڭ'),
    ('Where is the pharmacy', 'دورىخانا قەيەردە'),
    ('My head hurts', 'بېشىم ئاغرىيدۇ'),
    ('I have a fever', 'قىزىپ قالدىم'),
    ('I have the flu', 'گىرىپ بولدۇم'),
    ('I am allergic to nuts', 'ياڭاقلارغا ئاللېرگىيەم بار'),
    ('I lost my passport', 'پاسپورتۇمنى يوقاتتىم'),
    ('My phone was stolen', 'تېلېفونۇم ئوغۇرلاندى'),
    (
      'How many times a day should I take this',
      'كۈندە قانچە قېتىم بۇنى ئېلىشىم كېرەك'
    ),
  ],
};

/// Opens the phrases. A tap on one looks it up, which shows what each word does.
void showPhrases(BuildContext context, String script) =>
    showWordSheet(context, (_) => PhraseBook(script));

class PhraseBook extends StatefulWidget {
  const PhraseBook(this.script, {super.key});

  final String script;

  @override
  State<PhraseBook> createState() => _PhraseBookState();
}

class _PhraseBookState extends State<PhraseBook> {
  static var _topic = phrases.keys.first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), script = widget.script;
    final shown = phrases[_topic]!;
    return SizedText(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
          child: Row(children: [
            Expanded(child: Text('Phrases', style: theme.textTheme.titleLarge)),
            TextButton.icon(
              icon: const Icon(Icons.school_outlined, size: 20),
              label: const Text('Practise'),
              onPressed: () => showPhrasePractice(context, shown, script),
            ),
          ]),
        ),
        ScrollConfiguration(
          behavior: ScrollConfiguration.of(context)
              .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(spacing: 8, children: [
              for (final topic in phrases.keys)
                ChoiceChip(
                  label: Text(topic),
                  selected: topic == _topic,
                  onSelected: (_) => setState(() => _topic = topic),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            // A new topic begins at its top.
            key: ValueKey(_topic),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              for (final (english, said) in shown)
                _phrase(context, english, said),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Text(
                    'Made by the dictionary’s rules, and not yet checked by a '
                    'Uyghur speaker. Tap a phrase to see its words.',
                    style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _phrase(BuildContext context, String english, String said) {
    final theme = Theme.of(context), script = widget.script;
    return InkWell(
      onTap: () {
        Navigator.of(context).pop();
        lookUp(english);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
        decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(color: theme.colorScheme.outlineVariant))),
        child: Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(english, style: theme.textTheme.bodyLarge),
              Uyghur(said, script, size: 19, weight: FontWeight.w600),
              if (script == 'arabic')
                Text(inScript(said, 'latin'),
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
          ),
          CopyButton(said, script),
        ]),
      ),
    );
  }
}
