import Foundation

var checked = 0
func expect(_ passed: @autoclosure () -> Bool, _ explanation: String,
            file: String = #file, line: Int = #line) {
    if !passed() {
        FileHandle.standardError.write(Data("FAIL \(file):\(line)  \(explanation)\n".utf8))
        exit(1)
    }
    checked += 1
}
let start = ProcessInfo.processInfo.systemUptime
let model = try LanguageModel(directory:URL(fileURLWithPath:CommandLine.arguments[1]))
let loadMS = (ProcessInfo.processInfo.systemUptime-start)*1000
let engine = EnglishEngine(model:model)
let composer = Composer(engine:engine)
let defaults = Preferences()
func suggest(_ word: String, _ before: String = "and ") -> Suggestions {
    engine.suggest(word,context:TextContext(before),settings:defaults)
}
func type(_ word: String, _ before: String = "") {
    for ch in word { _ = composer.process(.text(ch), before:before) }
}
expect(model.vocabulary.count > 80000 && model.pairCount > 200000, "dictionary coverage")
expect(suggest("hel","").words.first == "Hello","prefix title")
expect(suggest("hel").words.first == "hello","mid sentence")
expect(suggest("elect", "I study ").words.contains("electrical"), "technical vocabulary")
expect(suggest("eng","electrical ").words.first == "engineering","contextual completion")
expect(suggest("li","I would ").words.first == "like","two words rank a typed prefix")
expect(suggest("fo","Thank you ").words.first == "for","common phrase with prefix")
expect(suggest("ab","We talk ").words.first == "about","corpus ranks a typed prefix")
for before in ["", "I would ", "Hello ", "I look forward ", "We talk ", "electrical ", "Thank you ", "Hello. "] {
    let empty = suggest("", before)
    expect(empty.typed.isEmpty && empty.words.isEmpty && empty.automatic == nil,"no suggestions without a prefix after " + before)
}
func expectClosed(_ detail:String, line:Int = #line) {
    expect(composer.raw.isEmpty && composer.result.words.isEmpty && composer.result.typed.isEmpty &&
        composer.result.automatic == nil && !composer.hasPanel && !composer.canExpand &&
        !composer.expanded && !composer.navigated && !composer.numbered &&
        composer.visible.isEmpty && composer.highlighted == nil, "closed after " + detail, line:line)
}
for (bad,good) in ["teh":"the", "recieve":"receive","wrold":"world", "definately":"definitely", "langauge":"language","dont":"don't", "im":"I'm"] {
    expect(suggest(bad).automatic == good, "fix \(bad) -> \(good)")
    expect(suggest(bad).words.first == good, "first choice \(bad)")
}
expect(suggest("univeristy").words.first == "university", "general adjacent swap")
expect(suggest("univeristy").automatic == "university","high confidence repair")
expect(suggest("computre").words.contains("computer"), "general correction")
for word in ["their","form","hell","cant","ill","it","SwiftUI","HTTP","OpenAI","fooBar","hel","futur","pre","impor","x","them"] {
    expect(suggest(word).automatic == nil, "preserve \(word)")
}
expect(suggest("h","Test!  ").typed == "H", "punctuation")
expect(suggest("h","Test.\n").typed == "H", "new line")
expect(suggest("t","Ask Dr. ").typed == "t","abbreviation")
expect(suggest("i","hello ").typed == "I","pronoun")
expect(suggest("i'm","hi ").typed == "I'm","contraction")
expect(suggest("in","hi ").typed == "in","avoid capitalizing every i")
expect(suggest("e","… ").typed == "e","continuation")
expect(suggest("w","what? ” ").typed == "W","quotes")
for fragment in ["https://","me@","file.","user_","/usr/","fooBar","var1", "\u{0023}"] {
    let r = suggest("teh",fragment)
    expect(r.words.isEmpty && r.automatic == nil && r.typed == "teh","literal \(fragment)")
}
type("teh")
expect(composer.process(.space) == .insert("The "), "correction on space")
expectClosed("corrected word")
expect(composer.process(.backspace,before:"The ") == .replace(suffix:"The ",with:"Teh"),"undo")
type("teh")
_ = composer.process(.space)
expect(composer.process(.backspace,before:"text ") == .pass,"stale undo ignored")
type("hel")
expect(composer.process(.space) == .insert("Hello "),"space accepts prefix")
expectClosed("prefix completion")
expect(composer.process(.backspace,before:"Hello ") == .replace(suffix:"Hello ",with:"Hel"),"undo completion")
type("hel")
expect(composer.process(.tab) == .insertAndPass("Hel"), "Tab never accepts a completion")
expect(!composer.hasPanel, "Tab closes candidate choices")
type("hel")
expect(composer.process(.text("1")) == .insert("Hello"),"digit")
type("hel")
expect(composer.process(.escape) == .insert("hel"),"escape preserves raw")
type("hello")
expect(composer.process(.space) == .insert("Hello "), "normal word")
expectClosed("Hello ")
expect(composer.process(.text("1")) == .pass,"digits immediately return to the editor")
type("would","I ")
expect(composer.process(.space) == .insert("would "), "context commit")
expectClosed("I would ")
expect(composer.process(.tab,before:"I would ") == .pass,"Tab goes to app")
type("would","I ")
_ = composer.process(.space,at:1)
expectClosed("a word with strong context")
expect(composer.process(.space,before:"I would ",at:1.65) == .pass,"slow space stays literal")
expectClosed("a second space")
expect(composer.process(.space,before:"I would  ",at:2.3) == .pass,"no chain of words")
type("would","I ")
_ = composer.process(.space,at:2.5)
expect(composer.process(.move(1)) == .pass,"arrow goes to editor after space")
expectClosed("arrow without a prefix")
expect(composer.process(.space,before:"I would ",at:2.6) == .pass,"no implicit next word")
type("ab","We talk ")
expect(composer.highlighted == 0 && composer.process(.space) == .insert("about "),"accept a contextual prefix without navigation")
expectClosed("We talk about ")
type("li","I would ")
expect(composer.highlighted == 0 && composer.visible.first == "like","typing a prefix activates its completion")
expect(composer.process(.space,at:3) == .insert("like "), "prefix then space")
expectClosed("I would like ")
expect(composer.process(.space,before:"I would like ",at:3.6) == .pass,"no implicit to after like")
expect(composer.process(.text("t"),before:"I would like ") == .mark("t"),"new word begins with typed letter")
expect(composer.hasPanel && composer.raw == "t","list reopens for a new prefix")
expect(composer.process(.backspace) == .mark(""),"remove last character")
expectClosed("deleting the whole prefix")
type("hel")
expect(composer.process(.pick(0)) == .insert("Hello"),"click to complete current word")
expectClosed("mouse choice")
expect(composer.process(.space,before:"Hello",at:4) == .insert(" "),"space after click")
expectClosed("space after a mouse choice")
expect(composer.process(.space,before:"Hello ",at:4.2) == .replace(suffix:" ",with:". "),"period after a mouse choice")
type("hel")
expect(composer.process(.text("+")) == .consume && composer.expanded, "expand before space")
expect(composer.process(.space) == .insert("Hello "), "space accepts an expanded completion")
expectClosed("commit from expanded view")
type("hel")
_ = composer.process(.text("+"))
_ = composer.process(.text("+"))
let firstOnPage = composer.visible[0]
expect(composer.process(.space) == .insert(firstOnPage+" "),"space accepts paged selection")
expectClosed("second page accepted")
type("teh")
expect(composer.process(.text(",")) == .insert("The,"),"correction at punctuation")
expectClosed("punctuation")
for word in ["the", "world", "test", "of", "engineering", "a", "hello", "would", "you", "like"] {
    type(word, "I ")
    expect(composer.process(.space) == .insert(word + " "), "literal commit " + word)
    expectClosed(word)
}
for word in ["hello","would","to","I","he","how","subject","x","es","X","well"] {
    type(word,"get ")
    expect(composer.highlighted == nil,"no highlight for complete or ambiguous text "+word)
    composer.clear()
}
type("hel")
expect(composer.highlighted == 0 && composer.raw == "hel", "completion has solid highlight")
composer.clear()
type("teh")
expect(composer.highlighted == 0 && composer.visible.first == "The", "correction has solid highlight")
composer.clear()
type("he")
expect(composer.canExpand, "expandable")
_ = composer.process(.toggleExpanded)
expect(composer.visible.count == 9 && composer.expanded,"expand")
_ = composer.process(.page(1))
expect(composer.pageStart == 9,"page down")
_ = composer.process(.escape)
expect(!composer.expanded && composer.raw == "he", "collapse without losing text")
let pick = composer.visible[0]
expect(composer.process(.pick(0)) == .insert(pick),"click")
type("he")
let second = composer.visible[1]
_ = composer.process(.move(1))
expect(composer.process(.space) == .insert(second + " "),"arrow then space")
expectClosed("selected word")
type("hello")
expect(composer.process(.bypass) == .insertAndPass("Hello"), "shortcut")
type("hello")
expect(composer.process(.enter) == .insertAndPass("Hello"), "return forwarded")
type("user")
expect(composer.process(.text("@")) == .insert("user@"),"email")
expect(composer.process(.text("d"),before:"user@") == .pass,"email continuation")
type("he")
expect(composer.process(.backspace) == .mark("H"), "delete one")
expect(composer.process(.backspace) == .mark("") && !composer.hasPanel,"delete last")
expect(defaults.doubleSpacePeriod, "double space enabled by default")
type("hel")
expect(composer.process(.space) == .insert("Hello "),"space select mode")
type("i")
expect(composer.process(.space) == .insert("I "), "space keeps I")
type("would","I ")
expect(composer.process(.space) == .insert("would "), "space keeps would")
expectClosed("I would without a new prefix")
type("electrical","I study ")
expect(composer.process(.space) == .insert("electrical "), "space keeps complete words")
type("eng","I study electrical ")
expect(composer.process(.space) == .insert("engineering "), "space keeps contextual suggestions")
expectClosed("technical completion")
type("hi")
expect(composer.process(.space) == .insert("Hi "), "space keeps hi")
type("teh")
expect(composer.process(.space) == .insert("The "), "space still fixes")
composer.settings = Preferences(predictions:false,capitalize:false,corrections:false,doubleSpacePeriod:false,numbersSelect:false)
type("teh")
expect(!composer.hasPanel && composer.process(.space) == .insert("teh "), "all switches off")
composer.settings = defaults
// Use explicit monotonic timestamps. None of these tests depends on wall time.
type("hel")
expect(composer.process(.space,at:10) == .insert("Hello "),"first press is immediate")
expectClosed("one space before double tap")
expect(composer.process(.space,before:"Hello ",at:10.19) == .replace(suffix:" ",with:". "),"fast double space")
expect(!composer.hasPanel && !composer.waitingForSpace,"clear double space state after period")
expect(composer.process(.backspace,before:"Hello. ",at:10.25) == .replace(suffix:". ",with:" "),"undo period")
type("hello")
_ = composer.process(.space,at:20)
expect(composer.process(.space,before:"Hello ",at:20.32) == .replace(suffix:" ",with:". "),"full word period")
expect(composer.process(.text("w"),before:"Hello. ",at:20.5) == .mark("W"),"capitalize following sentence")
composer.clear()
type("teh")
_ = composer.process(.space,at:30)
expect(composer.process(.space,before:"The ",at:30.2) == .replace(suffix:" ",with:". "),"typo then period")
type("hel")
_ = composer.process(.space,at:31)
expect(composer.process(.space,before:"Hello ",at:31.46) == .pass,"slow second space stays literal")
type("hello")
_ = composer.process(.space,at:31.47)
expectClosed("no world before its prefix")
type("worl","Hello ")
expect(composer.process(.space,before:"Hello ",at:31.5) == .insert("world "),"world after typed prefix")
expectClosed("Hello world ")
expect(composer.process(.space,before:"Hello world ",at:31.6) == .replace(suffix:" ",with:". "),"period after predicted word")
expect(composer.process(.space,before:"Hello world. ",at:31.7) == .pass, "no repeated period")
type("hello")
_ = composer.process(.space,at:32)
expect(composer.process(.space,before:"Other ",at:32.1) == .pass,"stale candidate context")
type("hello")
_ = composer.process(.space,at:33)
_ = composer.process(.escape,at:33.1)
expect(composer.process(.space,before:"Hello ",at:33.2) == .pass,"escape cancels double tap")
type("hello")
_ = composer.process(.space,at:33.3)
expect(composer.process(.move(1),at:33.31) == .pass, "no hidden selection after Space")
expect(composer.process(.space,before:"Hello ",at:33.4) == .pass, "no hidden acceptance")
expectClosed("arrow then Space without text")
composer.clear()
for text in ["", " ", "  ", "Hi.", "What?", "Done!", "Hello,", "ok…","hi!", "hello。", "end:", "user@mail.com", "/usr/bin", "file_name", "https://example.org", "site.com", "3.14", "v2.1", "“Hi!”", "word\n"] {
    expect(!Composer.canEndSentence(text),"no period after "+text)
    _ = composer.process(.space,before:text,at:40)
    expect(composer.process(.space,before:text+" ",at:40.1) == .pass,"no punctuation side effect "+text)
    composer.clear()
}
for text in ["ready","well-being","I'm","finished)","“great”","grade 12","苹果"] {
    expect(Composer.canEndSentence(text),"allowed ending "+text)
    expect(composer.process(.space,before:text,at:42) == .insert(" "),"literal word then space")
    expect(composer.process(.space,before:text+" ",at:42.18) == .replace(suffix:" ",with:". "),"period after "+text)
    composer.clear()
}
composer.settings.doubleSpacePeriod = false
type("hello")
_ = composer.process(.space,at:50)
expect(composer.process(.space,before:"Hello ",at:50.1) == .pass,"period off leaves plain spaces")
composer.clear()
composer.settings = Preferences(predictions:false,capitalize:true,corrections:true,doubleSpacePeriod:true,numbersSelect:true)
type("hello")
_ = composer.process(.space,at:51)
expect(composer.process(.space,before:"Hello ",at:51.1) == .replace(suffix:" ",with:". "),"period works without predictions")
composer.clear()
composer.settings = defaults
type("hel")
expect(composer.process(.text("=")) == .consume && composer.expanded,"equals expands")
expect(composer.visible.count == 9 && composer.numbered, "expanded choices are numbered")
expect(composer.process(.text("+")) == .consume && composer.pageStart == 9,"plus turns page")
expect(composer.process(.text("-")) == .consume && composer.expanded && composer.pageStart == 0,"minus goes back")
expect(composer.process(.text("-")) == .consume && !composer.expanded,"minus collapses")
expect(composer.raw == "hel", "shortcut keys never become part of the word")
for dash: Character in ["−","—","–"] {
    expect(composer.process(.text("+")) == .consume && composer.expanded,"plus expands")
    expect(composer.process(.text(dash)) == .consume && !composer.expanded, "alternate dash collapses")
}
expect(composer.process(.space) == .insert("Hello "),"space after collapse")
expectClosed("space after shortcut collapse")
expect(composer.process(.text("=")) == .pass, "equals after space goes to the editor")
type("hel")
expect(composer.process(.text("=")) == .consume && composer.expanded && composer.numbered,"expanded typed prefix")
let ninth = composer.visible[8]
expect(composer.process(.text("9")) == .insert(ninth),"ninth candidate selection")
type("well","get ")
expect(composer.process(.text("-")) == .insert("well-"),"literal hyphen when compact")
expect(composer.process(.text("+")) == .pass,"literal plus without panel")
expect(composer.process(.text("=")) == .pass,"literal equals without panel")
expect(composer.process(.text("-")) == .pass,"literal minus without panel")
type("C")
expect(composer.process(.text("+")) == .insert("C+"),"C++")
type("hel")
_ = composer.process(.move(1))
expect(composer.process(.tab) == .insertAndPass("Hel"),"Tab after arrow still goes to editor")
for word in ["I","a","hi","ok","would","he","me","we","to","no","go","it","be","X","UK","HTTP","fooBar","SwiftUI"] {
    type(word, "this ")
    expect(composer.process(.space) == .insert(word+" "), "keep typed "+word)
    expectClosed("short or protected word")
}
for delta in [0.01,0.1,0.44,0.451,0.9,1.5,4.0] {
    composer.clear()
    type("would","I ")
    _ = composer.process(.space, at:80)
    var prefix = "I would "
    for step in 1...12 {
        let edit = composer.process(.space, before:prefix, at:80 + delta * Double(step))
        expectClosed("repeated space")
        if step == 1 && delta <= Composer.doubleSpaceInterval {
            expect(edit == .replace(suffix:" ",with:". "), "quick double space only adds punctuation")
            prefix = "I would. "
        } else {
            expect(edit == .pass,"repeated spaces cannot produce words")
            prefix.append(" ")
        }
    }
}
var times = [Double]()
let queries = ["t","th","thi","ty","univeristy","electr","zzzzqq","wrongly","dict","com","wondreful","smartphon","it","s","f","hel","abcdeghijklmno"]
var checksum = 0
for _ in 0..<50 {
    for input in queries {
        let now = ProcessInfo.processInfo.systemUptime
        checksum += suggest(input).words.count
        times.append((ProcessInfo.processInfo.systemUptime-now)*1000)
    }
}
times.sort()
print("PASS · \(checked) checks · \(model.vocabulary.count) words · \(model.pairCount) pairs")
print(String(format:"load %.2f ms · %d local lookups · median %.3f ms · p95 %.3f ms · max %.3f ms · checksum %d",loadMS,times.count,times[times.count/2],times[times.count*95/100],times.last!,checksum))
