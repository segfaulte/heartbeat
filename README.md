# Heartbeat

A dance music workstation for the Mac that you drive by talking to it. Say what kind of song you want, pick a hook, and let it build the rest. Then point at any place and say what should change. Every control is there when you want your hands on it.

## Install it

You need a Mac with Apple silicon and macOS 15 or later.

    curl -fsSL https://raw.githubusercontent.com/segfaulte/heartbeat/main/install.sh | bash

This gets the newest version from GitHub and puts it in Applications. Run it again to update.

## Build it yourself

You need Apple's command line tools (`xcode-select --install`). `toolchain.sh` gets the Blood compiler, once.

    git clone https://github.com/segfaulte/heartbeat.git
    cd heartbeat
    ./toolchain.sh
    ./make-app.sh
    open build/Seahawk.app

"Seahawk" was the first name of the project, and some files keep it.

The agent runs through a command already on this Mac, with the account signed in there. Your song is sent to that service as text when you ask for something. Nothing else leaves the machine.

## Use it

- **New song, in four steps:** New asks what kind of song you want, then lets you pick a hook and a lead, then tempo, groove, drums, color and space, then how the song unfolds. The arrangements fit what you chose, from "Safe and simple" to "Big finish", and each is drawn as how strong the song is from start to end. "Empty" or "Close" leaves the steps at any time, to work by hand. The drums on offer suit the song, and each is a beat with its own kit.
- **Start with a hook:** tell the chat what kind of song you want: a song you love, an artist or a mood. The agent writes four hooks and four leads in that spirit. They are new tunes, not copies of the song you name. Click one to hear it and pick it; its notes open in the piano roll. Then go on to the next step, ask for other ideas, or keep just what you picked. In a song that already has music, ask for a hook to get a few to choose from. Hook and lead play together, as loud as each other whatever they are played on; Hook and Lead at the top right let you hear one alone. The key comes with the hook and stays, so that the tunes never clash.
- **One editor at a time:** under the song, the tabs switch between Sound, Notes, Channels, Quick parts, and Feel and mix. Notes shows up to four of the chosen bars, eight on a wide window.
- **Change one place:** drag across the song, or right-click a bar, a step, a note, a dial or a channel, and say what you want.
- **Pick from a few:** sounds, effects, hooks, whole-song changes and requests at a place all come back as options in the same window. Play them, compare with how it was, ask for others in your own words, and pick. Until you pick, your song stays as it was. A clear request in the chat is simply done.
- **Make a sound:** on the Sound tab, say what you want to hear, such as "glass bells in the rain". You get three versions of the instrument with its effects. "Improve" does the same from the sound you have.
- **Stack effects:** above the instrument sits its stack, up to eight deep. Add ready-made ones, or describe one, such as "a train in a tunnel". Drag the cards to change the order, click one for its dials, and turn its amount up or down.
- **Change the whole song:** ask in the chat, or open Feel and mix, which has Tempo, Groove, Drums, Color and Space. Each opens choices that you hear at once on the whole song. Restyle, and anything marked as written by the agent, needs a new arrangement: the screen waits while the agent writes it around your tune. Undo brings the old song back.
- **Loose or strict:** a right-click request is loose by default, so the agent may also change what is around that place. Strict keeps it to exactly that place.
- **Sounds from hits:** open Sound, then Hits. Each sound has a plain name and a song it is known from, such as "Festival lead", as in Levels by Avicii. Click one to hear it and put it on the chosen channel. All of them are made inside Heartbeat to resemble the kind of sound on the record; none is a recording.
- **Drums and moments:** under Quick parts, twelve beats, from house to breakdown, and one press for a build-up, a drop hit, a fill or a fall.
- **Chords and lines:** under Quick parts, quick chords, basslines, arps, leads and guitar riffs. Type your own chords, such as `Am | F | C | G`, and the other parts follow them.
- **Feel:** give the chosen bars a build, a filter that opens, shuffle or half time. A feel changes how those bars are played and leaves the written notes alone. "As written" takes it off.
- **Channels:** up to 128 channels. Add makes a new one, Duplicate copies one with its notes and effects, Remove takes it out. Scroll for more.
- **Around the song:** scroll or drag the strip under the song to move, pull the strip's ends (or hold Cmd and scroll) to zoom. Double-click a bar to play from there. A song can be 512 bars long.
- **Live Recording:** in the top bar. Press Record: the song plays, and the effect buttons come alive. Hold one for a stutter, a filter sweep, an echo or a tape stop, or press one for a drum fill, a snare roll, a riser or an impact, with the mouse or with the keys 1 to 8 and Q to R. While it records, the whole keyboard belongs to the effects; Space or Escape stops. Each effect gets a track of its own under the channels, where a click takes one out. Fills go to channels named after them.
- **Energy:** the row over the song shows how strong each bar is. Draw a line there and press Follow my line, and the agent rearranges the song to match.
- **Ideas for this song:** cards in the chat that come from the song that is open, such as an intro that is thin. Click one to get options to hear.
- **Wizard:** opens the four steps again for the song you have, with what it uses now marked. Another hook or lead goes wherever the old one played; settings change the song at once; a new kind or arrangement is written by the agent. Your own edits stay, except where a new kind or arrangement moves the music. Undo takes any of it back.
- **Party and Theme:** in the top bar. Party lets lights behind the controls move with the kick, the bass and the highs; it is on until you turn it off. Theme colors the whole app: Deep sea, Blood, Ultraviolet, Acid, Gold, Ice or Silver. Both stay as you left them.
- **Chat:** the arrow folds it away. The box grows as you write; Enter sends, Shift+Enter starts a new line.
- **Keys:** Space plays, Cmd+Z undoes, Cmd+C, V and D copy, paste and repeat bars, Cmd+S saves, Cmd+E exports a WAV file, Esc closes the small prompt or stops the agent.

## Choose the agent

Setup, at the top right, picks Codex, Claude, OpenCode or a command of your own. The steps are the same for each: the model, how long it thinks, any extra options, the command it runs, and a test. The choice stays on this Mac and is never saved in a song.

Codex, Claude and OpenCode are started without a shell, web access or connected apps, because a song from someone else is part of what they read. A command of your own runs exactly as you type it, so that is yours to look after. It gets the request on its input, or as a file where you write `{file}`, and prints its answer.

## Share a song

Save writes one JSON file with everything in it: notes, chords, feels, channels and effects. Anyone with Heartbeat can open it. Older `.seahawk` songs still open, without the voice track they may have had.

The song you are working on saves itself to `~/Library/Application Support/Seahawk`.

## How it is built

Written in [Blood](https://blood-lang.org) 0.0.23, kept inside `.toolchain/`. An early language, so the version is pinned.

| Where | What |
|---|---|
| `src/dsp.blood` | Instruments, effects and mixer. Runs on the audio thread and never allocates memory. |
| `src/electro.blood` | Supersaws, gliding basses, growls, FM, cowbells and risers. |
| `src/horns.blood`, `src/instruments.blood`, `src/pedals.blood` | Horns, piano, organ and cymbals; strings, bells and wind; the 24 effects and the engine that runs them in a stack. |
| `src/sounds.blood` | The list of instruments, and the record each is known from. |
| `src/song.blood`, `src/theory.blood` | The song, and the quick parts. |
| `src/ai.blood` | What the agent is told, and how its answer is checked and limited to the chosen place. |
| `src/drums.blood`, `src/loud.blood` | Ready-made beats with their kits; how loud each instrument is, to match hooks and leads. |
| `src/ideas.blood` | Hooks and leads to start a song from. |
| `src/wizard.blood`, `src/begin.blood` | The four steps of a new song, and its arrangements; going back to them later. |
| `src/live.blood`, `src/punch.blood` | The effects played while recording; how they and the recordings in older songs sound. |
| `src/spark.blood` | The energy row, and ideas that come from the open song. |
| `src/party.blood` | The lights behind the controls, and the themes. |
| `src/pen.blood` | The box you write to the agent in. |
| `src/choose.blood` | The window that every set of options opens in. |
| `src/sound.blood`, `src/effects.blood` | The Sound tab and its stack; the ready-made effects. |
| `src/monitor.blood`, `src/deck.blood`, `src/globe.blood` | The top bar and the rows of the song view; Setup; changes to the whole song. |
| `src/scene.blood`, `src/app.blood`, `src/main.blood` | Layout, behaviour and window. |
| `native/` | The Mac side: CoreAudio, Metal shaders, background commands. A Windows or Linux version needs its own copy of this folder. |

Tests: `PATH=$PWD/.toolchain/bin:$PATH BLOOD_TOOLCHAIN=local blood test`. For a run without a window, set `SEAHAWK_SCRIPT` to a file of steps (see `src/drive.blood`) and `SEAHAWK_DIR` to a scratch folder. `SEAHAWK_SIZE=1920x1080` tries another window size, and the step `lint name` lists text and controls that overlap, or that sit under the Mac's window buttons.
