const el=document.querySelector('.cm-content');
if(!el) return 'no-editor';
const v=el.cmView&&el.cmView.view;
if(!v) return 'no-view';
v.dispatch({changes:{from:0,to:v.state.doc.length,insert:"name: Reader and sheet tests\n\non:\n  push:\n    branches: [main]\n  workflow_dispatch:\n\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: actions/checkout@v4\n\n      - uses: subosito/flutter-action@v2\n        with:\n          channel: stable\n          cache: true\n\n      # the app is one file at the repo root; the CI copies it into a real project\n      - name: Run the reader and seven-sheet tests\n        run: |\n          mkdir -p lib assets/fonts\n          cp main.dart lib/main.dart\n          curl -sSL -o assets/fonts/Amiri-Regular.ttf \"https://github.com/google/fonts/raw/main/ofl/amiri/Amiri-Regular.ttf\"\n          curl -sSL -o assets/fonts/Cairo.ttf \"https://github.com/google/fonts/raw/main/ofl/cairo/Cairo%5Bslnt%2Cwght%5D.ttf\"\n          flutter pub get\n          flutter test --reporter expanded\n"}});
v.focus();
return v.state.doc.length;