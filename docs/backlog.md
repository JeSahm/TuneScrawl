# TuneScrawl — Product Backlog (Lab 3)

Prioritized with MoSCoW. Every story is written as role / want / so-that, with Given–When–Then acceptance criteria (including a negative case) and the research evidence it traces back to.

---

## MVP Slice

### Story 1 — Capture an idea and see it as sheet music immediately

As an aspiring musician who has an idea for a song, I want to record my idea the moment it comes to me and immediately see it as sheet music so that I don't lose the idea before I have a chance to write it down or share it with someone else.

**Acceptance criteria**

- Given a user has a musical idea in the moment, when they open the app and hum or play it, then a sheet music transcription appears without requiring any setup steps beforehand.
- Given the transcription is created, when the user views it, then it's saved automatically within the app so the idea isn't lost if the user closes the app.
- Given a saved transcription exists, when the user returns to the app later, then they can find and reopen that transcription.
- *(Negative case)* Given the user is interrupted mid-recording or closes the app accidentally, when they reopen the app, then the partial recording/idea is either recovered as a draft or the user is clearly notified it wasn't saved.

**Evidence** — Product research interview (1 participant): "When I have an idea for a song, I want to have my idea transcribed so I can give someone my music."

### Story 2 — Transcribe immediately, with no third party in the loop

As an aspiring musician who currently has to send a friend or paid transcriber my recorded audio and wait for them to interpret it, I want the app to transcribe my idea immediately after I record it so that I can share accurate sheet music with someone else right away, without waiting on another person.

**Acceptance criteria**

- Given a user finishes recording a hummed or played idea, when the recording ends, then a transcription is generated and viewable within the same session — no waiting period or third-party involvement required.
- Given the transcription is ready, when the user shares it with another person, then that person can view standard sheet music notation without needing anything from the original user beyond the shared file/link.
- Given a recipient receives the shared transcription, when they view it, then it faithfully represents the melody the original user recorded.
- *(Negative case)* Given the transcription process fails or times out, when this happens, then the user is clearly notified the transcription didn't complete, rather than being shown a blank or partial result.

**Evidence** — Product research interview (1 participant): "today, you have to record it, then submit your recorded audio to someone, whether it be a friend or someone you pay to do it, to transcribe it onto sheet music."

---

## Must Have

### Story 3 — Accurate transcription from voice or instrument

As an aspiring musician who sometimes composes by singing and other times by playing an instrument, I want the app to accurately transcribe my idea regardless of whether I sang it or played it on an instrument so that I'm not limited to only one way of getting my ideas out.

**Acceptance criteria**

- Given a user records their idea by singing/humming, when the recording ends, then a transcription is generated with the same accuracy standard as an instrument-based recording.
- Given a user records their idea by playing an instrument, when the recording ends, then the app produces a transcription without requiring the user to specify which instrument was used beforehand.
- Given the same melody is recorded once by singing and once by playing an instrument, when both transcriptions are compared, then they produce matching (or near-identical) sheet music output.
- *(Negative case)* Given a user records using an input the app can't reliably process, when transcription is attempted, then the app identifies that it couldn't confidently process the input and asks the user to try a single, clear source rather than producing a corrupted or misleading transcription.

**Evidence** — Drawn from the pitch statement: "an application that can hear a tune that's sung or played and convert it into sheet music through tonal recognition."

### Story 4 — Break the result into small, low-effort next steps

As an aspiring musician who's tried self-teaching before and given up, I want the app to break my transcribed idea into small, low-effort next steps rather than a full sheet of finished notation so that I don't feel overwhelmed and quit like I have with past self-teaching attempts.

**Acceptance criteria**

- Given a transcription has been generated, when the user views it, then the app offers an option to view it broken into short segments rather than only the full piece at once.
- Given a user selects a segment, when they interact with it, then the app presents one clear, actionable next step.
- Given a user completes a segment, when they finish it, then the app marks it as done and surfaces the next segment automatically.
- *(Negative case)* Given a user has not interacted with the app in several days after starting a transcription, when they return, then the app resumes at the exact segment they left off on rather than forcing them to restart from the beginning.

**Evidence** — Product research interview (1 participant): "Getting started in learning was the biggest hurdle, feels like a task too big at times" and "trying to learn to play the guitar, difficult to find beginner video of songs she wanted to learn."

### Story 5 — Never lose an idea to an interruption

As an aspiring musician who's mid-recording or using the app when something interrupts me, I want my idea to be automatically preserved even if I lose connection, get interrupted, or close the app so that I never lose a musical idea to a technical or situational accident.

**Acceptance criteria**

- Given a user is recording or has just finished recording an idea, when the app is interrupted, then the in-progress or completed recording is automatically saved as a draft without requiring manual action.
- Given a draft has been auto-saved, when the user reopens the app, then the draft is clearly visible and resumable.
- Given a user finishes a session normally, when they close the app, then the finished transcription persists exactly as it was without any further action needed.
- *(Negative case)* Given the auto-save process itself fails, when the user reopens the app, then the app explicitly notifies the user that the idea was not saved, rather than silently losing it with no indication anything went wrong.

**Evidence** — Product research interview (1 participant): inferred from the "Job the product does" note, since losing that idea before capture defeats the core job.

---

## Should Have

### Story 6 — Trustworthy, self-verifiable accuracy

As an aspiring musician who's used to relying on a friend who knows music theory to check their work, I want to be able to trust that the app's transcription is accurate so that I don't need a second opinion from someone else before sharing my music.

**Acceptance criteria**

- Given a transcription has been generated, when the user views it, then the app displays a confidence indicator for the notation as a whole or per-section.
- Given a section of the transcription has low confidence, when the user views it, then that specific section is visually flagged rather than presented identically to high-confidence sections.
- Given the user wants to double-check accuracy, when they play back the transcription, then the audio played matches exactly what's shown in the notation.
- *(Negative case)* Given the recording quality was poor enough that the app cannot generate a reliable transcription, when this happens, then the app flags the entire result as unreliable and prompts a re-record rather than presenting a low-quality guess as finished.

**Evidence** — Product research interview (1 participant), framed from the "Biggest Unknown" note: "my biggest unknown is whether or not people would find this better than just having one friend who is well versed in music theory or learning it themselves."

### Story 7 — Understandable without formal training

As an aspiring musician who doesn't know standard music terminology, I want the app to present my transcription in a way I can still understand even without formal training so that the notation is useful to me and not just useful to whoever I hand it off to.

**Acceptance criteria**

- Given a transcription is generated, when the user views it, then any music-theory terms shown are accompanied by a plain-language tooltip accessible with a single tap.
- Given a user has no theory background, when they view the notation, then they can still identify basic structure through visual cues.
- Given the user wants to hand off the transcription to someone else, when they export it, then the export remains in standard, unmodified music notation.
- *(Negative case)* Given a user taps on a notation element with no available explanation, when they request help, then the app clearly states it doesn't have an explanation rather than showing a broken tooltip.

**Evidence** — Product research interview (1 participant), drawn from the "Who It's For" note: "this is for aspiring musicians who cannot read or write sheet music but know music by ear."

### Story 8 — Free or low-cost alternative to paid transcription

As an aspiring musician who's currently paying someone to transcribe my music, I want a free or low-cost way to get the same result so that I don't have to spend money every time I have a new idea.

**Acceptance criteria**

- Given a user records a musical idea, when the transcription is generated, then no payment or paywall is required to view the basic sheet music output for that single idea.
- Given a user compares the cost of the app to paying a person to transcribe, when they use the app repeatedly over time, then the cumulative cost remains lower than what they were previously paying.
- Given a user wants more advanced features, when they hit a usage limit or premium feature, then any upsell is clearly separated from the core transcription function, which remains accessible without payment.
- *(Negative case)* Given a free-tier user reaches a usage cap, when they attempt another transcription beyond the cap, then the app clearly states the limit was reached and what it costs to continue, rather than silently failing or degrading quality.

**Evidence** — Product research interview (1 participant): "today, you have to record it, then submit your recorded audio to someone, whether it be a friend or someone you pay to do it, to transcribe it onto sheet music."

---

## Could Have

### Story 9 — Generate guitar tabs or chord diagrams

As a self-taught guitarist who learns primarily from video tutorials, I want the app to generate tabs or chord diagrams from my transcribed sheet music so that I can actually learn to play the melody I composed, not just look at notation I can't read.

**Acceptance criteria**

- Given a sheet music transcription exists for a melody, when the user selects "generate tab," then a guitar tab version of that melody is produced and displayed.
- Given a tab has been generated, when the user views it, then it includes measurable, standard tab notation that a guitarist unfamiliar with the project could read and play from.
- Given a tab is generated, when the user taps "play along," then a slowed-down audio or metronome reference plays alongside the tab.
- *(Negative case)* Given the transcribed melody contains notes or chords outside a standard guitar's playable range, when tab generation is attempted, then the app flags the unplayable section rather than silently producing an inaccurate tab.

**Evidence** — Product research interview (1 participant): "youtube, specifically for guitar tutorials" and "Its difficult to self-teach... Some people will use tutorials for specific songs rather than learn to play in general."

### Story 10 — Zero-knowledge first-time exploration

As someone with no musical experience or background who has never played an instrument or read music, I want to explore the app's basic features with no prior knowledge required, so that I can get a low-pressure first taste of music creation without the "too big a task" feeling that normally stops me from starting.

**Acceptance criteria**

- Given a first-time user with no account setup or tutorial completed, when they open the app, then they can immediately record a hummed tune without being blocked by any theory-based setup step.
- Given the user has recorded a simple hum, when the recording ends, then the app produces some visible notation output and an audible playback.
- Given the user completes their first recording-to-playback cycle, when they finish, then the app surfaces a simple, jargon-free explanation of what happened.
- *(Negative case)* Given a user hums something extremely short, silent, or inconsistent, when the recording ends, then the app gives an encouraging, plain-language retry prompt rather than a confusing or blank result.

**Evidence** — Product research interview (1 participant): "Getting started in learning was the biggest hurdle, feels like a task too big at times."

### Story 11 — Organize ideas into a simple library

As an aspiring musician who wants to keep multiple song ideas going at once, I want to organize my transcribed ideas into a simple library so that I can come back to any idea later without confusion over which recording matched which idea.

**Acceptance criteria**

- Given a user has created more than one transcription, when they open the app, then all past transcriptions are listed in one place.
- Given multiple transcriptions exist, when the user views the library, then each entry displays enough identifying information that someone unfamiliar with the user's process could tell them apart.
- Given a user wants to revisit an idea, when they select an entry from the library, then it reopens exactly as it was left with no data loss.
- *(Negative case)* Given a user has many transcriptions with similar or no labels, when they search or scroll the library, then the app provides a way to search or filter rather than forcing an unusable, unsorted scroll.

**Evidence** — Product research interview (1 participant): inferred from the "Job the product does" note implying recurring, ongoing use.

---

## Won't Have (this release)

### Story 12 — Recognize an existing song and teach it back

As a beginner who wants to learn a song someone else has already written, I want to play or hum a tune I already know so the app recognizes it and shows me the notation so that I can practice and learn to play it without needing to already know sheet music.

**Acceptance criteria**

- Given a user plays or hums an existing, recognizable melody, when the recording ends, then the app identifies the tune and displays its correct sheet music notation, not just a raw transcription of the user's imperfect performance.
- Given the app has matched the tune, when the user views the result, then they can see the notation broken into practice-sized sections.
- Given the user is practicing, when they play along with the displayed notation, then the app can indicate whether they're on/off pitch and rhythm in real time.
- *(Negative case)* Given the user hums or plays a tune the app cannot confidently match to an existing song, when recognition fails, then the app clearly states it couldn't find a match rather than guessing incorrectly.

**Evidence** — Product research interview (1 participant): "tune recognizer that's user side so they can practice the music" and "Some people will use tutorials for specific songs rather than learn to play in general to play a wider variety."
