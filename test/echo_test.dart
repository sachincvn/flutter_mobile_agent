import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/src/conversation/echo.dart';

void main() {
  const said = 'Sure. I have opened the filter and selected Facebook. Should I apply it?';
  test('the assistant hearing itself is echo, even slightly misheard', () {
    expect(isEcho('I have opened the filter and selected Facebook', said), isTrue);
    expect(isEcho('I have open the filters and select Facebook should apply', said), isTrue);
    expect(isEcho('okay', said), isTrue); // too short to interrupt on
    // Hinglish said in Latin letters, heard back partly in Devanagari.
    expect(isEcho('ठीक है। Arjun का lead save हो गया', 'Theek hai, Arjun ka lead save ho gaya.'), isTrue);
  });

  test('the user talking over it is not echo', () {
    expect(isEcho('wait change the source to Google', said), isFalse);
    expect(isEcho('nahi Google select karo', said), isFalse);
  });
}
