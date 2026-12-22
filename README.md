# Life Manager

An AI-powered daily personal assistant built with Flutter. It keeps your tasks, routines and goals in one place and helps you plan your day.

## Features

- **Schedule and tasks:** add and delete tasks, set priorities, and search through them.
- **Repeating tasks:** set a task to happen once, daily (such as the five daily prayers), weekly and more.
- **AI chat:** builds a daily routine from your tasks and helps with other plans.
- **Nightly check-in:** reminds you of tomorrow's tasks at a time you choose.
- **Notification listener (optional):** with your permission, picks up meetings from messaging and mail apps and adds them to your schedule.
- **Statistics and weekly review:** see how your tasks are going.
- **Schedule export:** share your schedule with others.
- **Dark and light mode**
- **Life goals (in progress):** keep your goals and progress in view.

## Built with

Flutter, Firebase, Groq (AI) and OpenWeatherMap (weather).

## Getting started

1. Clone the repository and install the packages:

   ```bash
   git clone https://github.com/pakeezahtajwarwafa-dev/life-manager.git
   cd life-manager
   flutter pub get
   ```

2. Create a file named `secrets.json` in the project folder with your own keys:

   ```json
   {
     "GROQ_API_KEY": "your_groq_key",
     "WEATHER_API_KEY": "your_openweathermap_key"
   }
   ```

3. Run the app:

   ```bash
   flutter run --dart-define-from-file=secrets.json
   ```

The app is set up for the author's Firebase project. To use your own, replace `lib/firebase_options.dart` and `android/app/google-services.json`.

## Privacy

The notification listener reads incoming notifications, which can include personal messages. Their text may be sent to the AI service to find tasks.
