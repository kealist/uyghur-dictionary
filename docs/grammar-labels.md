# Grammar labels

`analyze` returns these labels, and `conjugate` and `decline` accept them. They are
the same in JavaScript, Dart and C#. Each example uses exactly the labels shown, and
you can pass them in any order.

## Who does it

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `1sg` | I | `past` `1sg` | كەلدىم | I came |
| `2sg` | you | `past` `2sg` | كەلدىڭ | you came |
| `2sg-polite` | you, polite | `past` `2sg-polite` | كەلدىڭىز | you came |
| `2sg-honorific` | you, very respectful | `imperative` `2sg-honorific` | كەلسىلە | please come |
| `3` | he, she, it or they | `past` `3` | كەلدى | he, she or they came |
| `1pl` | we | `past` `1pl` | كەلدۇق | we came |
| `2pl` | you, several people | `past` `2pl` | كەلدىڭلار | you all came |

## Time and mood

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `past` | past | `past` `3` | كەلدى | came |
| `present-future` | present or future | `present-future` `3` | كېلىدۇ | comes, will come |
| `progressive` | going on now | `progressive` `present-future` `3` | كېلىۋاتىدۇ | is coming |
| `past-perfect` | has done | `past-perfect` `3` | كەلگەن | has come |
| `pluperfect` | had done | `pluperfect` `1sg` | كەلگەنىدىم | I had come |
| `past-habitual` | used to | `past-habitual` `1sg` | كېلەتتىم | I used to come |
| `future-possible` | may or will do | `future-possible` `3` | كېلەر | may come |
| `conditional` | if | `conditional` `1pl` | كەلسەك | if we come |
| `optative` | wish | `optative` `3` | كەلگەي | may he or she come |
| `intention` | intends to | `intention` `1sg` | كەلمەكچىمەن | I intend to come |
| `imperative` | command | `imperative` `2sg-polite` | كېلىڭ | come! |
| `be-doing` | is engaged in doing | `be-doing` `past` `3` | كەلمەكتىدى | was in the middle of coming |
| `when` | just when | `past` `when` `1sg` | كېلىۋىدىم | just when I came |
| `reported` | apparently, it turns out | `past` `reported` `3` | كەپتۇ | apparently came |

## Changes to the verb

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `negative` | not | `negative` `past` `3` | كەلمىدى | did not come |
| `ability` | can | `ability` `present-future` `3` | كېلەلەيدۇ | can come |
| `passive` | is done | `passive` `past` `3` | يېزىلدى | was written |
| `causative` | makes someone do it | `causative` `past` `3` | يازدۇردى | had someone write |
| `reciprocal` | together, each other | `reciprocal` `past` `3` | يېزىشتى | wrote to each other |
| `completive` | completely, once and for all | `completive` `past` `3` | يېزىۋەتتى | wrote it down |
| `for-oneself` | for one's own benefit | `for-oneself` `past` `3` | يېزىۋالدى | wrote down for oneself |
| `continuative` | keeps doing | `continuative` `past` `3` | يېزىۋەردى | kept writing |

## Verb forms used inside a sentence

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `infinitive` | to do | `infinitive` | كەلمەك | to come |
| `verbal-noun` | the act of doing | `verbal-noun` | كېلىش | coming |
| `participle` | who or which did | `participle` `past` | كەلگەن | who came |
| `agent-noun` | the one who does | `agent-noun` | كەلگۈچى | the one who comes |
| `converb` | linked to another verb; comes with one of the labels below | `converb` `and-then` | كېلىپ | coming, and then |
| `and-then` | and then | `converb` `and-then` | كېلىپ | came and |
| `until` | until | `converb` `until` | كەلگۈچە | until coming |
| `since` | since, now that | `converb` `since` | كەلگەندىكىن | since coming |
| `in-order-to` | in order to | `converb` `in-order-to` | كەلگىلى | in order to come |
| `the-more` | the more | `converb` `the-more` | كەلگەنسېرى | the more one comes |
| `while` | while, as soon as | `converb` `while` | كەلگەچ | while coming |
| `because` | because | `converb` `because` | كەلگەچكە | because of coming |
| `repeated` | said twice: many, each, more strongly, or again and again | `converb` `repeated` | ماڭا-ماڭا | walking on and on |
| `no-sooner` | the verb and then its negative, no sooner … than | `negative` `converb` `and-then` `only` `no-sooner` | كىرە-كىرمەيلا | had hardly entered |
| `or-not` | the verb and then its negative after a hyphen, whether or not | `negative` `participle` `past` `having-or-being` `his-her-its-their` `accusative` `or-not` | كەلگەن-كەلمىگەنلىكىنى | whether he came |
| `and-such` | a word and its echo in پ or م: and such, and the like | `and-such` | چاي-پاي | tea and such |
| `enough-to` | enough to | `converb` `enough-to` | كەلگۈدەك | enough to come |
| `impossible-to` | impossible to, un…able | `impossible-to` | يازغۇسىز | impossible to write |
| `desire` | wants to | `desire` `my` | كەلگۈم | my wish to come |

## Nouns: number and case

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `plural` | more than one | `plural` | بالىلار | children |
| `accusative` | the object | `accusative` | بالىنى | the child (object) |
| `genitive` | of | `genitive` | بالىنىڭ | the child's |
| `dative` | to | `dative` | بالىغا | to the child |
| `locative` | in, at | `locative` | كىتابتا | in the book |
| `ablative` | from | `ablative` | كىتابتىن | from the book |
| `attributive` | the one that is there | `locative` `attributive` | كىتابتىكى | the one in the book |
| `like` | like | `like` | بالىدەك | like a child |
| `up-to` | as far as | `up-to` | كىتابقىچە | up to the book |
| `as-much-as` | as much as, in the manner of | `as-much-as` | بالىچە | as much as a child |
| `without` | without | `without` | بالىسىز | without a child |
| `having-or-being` | having, or being | `having-or-being` | بالىلىق | having a child |

## Nouns: whose

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `my` | my | `my` | بالام | my child |
| `your` | your | `your` | بالاڭ | your child |
| `your-polite` | your, polite | `your-polite` | بالىڭىز | your child |
| `your-plural` | your, several people | `your-plural` | بالاڭلار | your child |
| `our` | our | `our` | بالىمىز | our child |
| `his-her-its-their` | his, her, its or their | `his-her-its-their` | بالىسى | his or her child |

## Adjectives and numbers

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `comparative` | more | `comparative` | ياخشىراق | better |
| `diminutive` | nicely, rather: ‑غىنا, ‑قىنا, ‑گىنە, ‑كىنە | `diminutive` | ياخشىغىنا | nice and good |
| `ordinal` | -th | `ordinal` | ئۈچىنچى | third |
| `in-numbers-of` | by the | `in-numbers-of` | يۈزلەپ | by the hundred |
| `name-ending` | a friendly or respectful ending on a name: ‑جان, ‑خان, ‑ئاخۇن, ‑باي, ‑بەگ, ‑كام, ‑كا | `name-ending` | ئالىمجان | Alimjan, dear Alim |
| `surname` | a Russian-style family name: ‑وف, ‑وپ, ‑وۋ, ‑ۋا, ‑يېۋ | `surname` | ئالىموف | Alimov |
| `together` | as a group of | `together` | ئۈچەيلەن | the three together |

## Being, and small endings

| Label | Means | Labels used | Example | In English |
|---|---|---|---|---|
| `is` | is, am, are | `is` `1sg` | ياخشىمەن | I am good |
| `question` | question | `past` `3` `question` | كەلدىما | did he or she come? |
| `also-or-question` | also, or a question | `also-or-question` | بالىمۇ | the child too |
| `only` | only | `only` | بالىلا | only the child |
| `what-about-or-please` | after a noun, what about?; after a command, urging | `what-about-or-please` | بالىچۇ | what about the child? |
| `surely` | surely, after all, as you know | `surely` | بالىغۇ | it is the child, after all |
| `please` | makes a command softer | `imperative` `2sg` `please` | كەلگىنە | do come |
| `emphasis` | emphasis, or "and then" | `past` `3` `emphasis` | كەلدىدە | and so he, she or they came |
| `wondering` | I wonder | `past` `3` `question` `wondering` | كەلدىمىكىن | did he or she come, I wonder? |
| `certainly-or-some` | certainly, or some | `certainly-or-some` | بالىدۇر | surely a child |
| `said-to-be` | is said to be | `is` `said-to-be` | ياخشىمىش | is good, they say |
| `that` | that | `that` | بالىكى | the child that |
| `but` | but | `but` | بالىيۇ | the child, but |

## Notes on a word

| Label | Means |
|---|---|
| `old-form` | An older form of the ending |
| `old-spelling` | An older or loose spelling (باشلىغى, بولۇدۇغان, شۇئار for شوئار) or one with an ى too few or too many (كىشلەر, دوسىت), read as the standard word. Only `analyze` returns it |
| `reported-pluperfect` | Apparently had done |
| `supposed` | Presumably |
| `spoken` | A spoken form, such as ئۆزەم for ئۆزۈم |
