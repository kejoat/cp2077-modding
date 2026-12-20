// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Reads the texts of the marked options from the game's localization files in
// the player's language(s). The dialogue list hands scripts only the text of
// an option, no id; the table knows only ids. These files are the link.
//
// One file per tick, in memory only. Runs after every load, again when the
// language changed.

module JohnnyAffinity

public class JNAJob {
  public let file: Int32;
  public let path: String;
}

public class JNATickCallback extends DelayCallback {
  public func Call() {
    let svc: ref<JNAService> = JNAService.Get();
    if IsDefined(svc) {
      svc.OnTick();
    }
  }
}

public class JNAService extends ScriptableService {
  private let m_settings: ref<JNASettings>;
  private let m_table: ref<JNATable>;
  private let m_jobs: array<ref<JNAJob>>;
  private let m_token: ref<ResourceToken>;
  private let m_waits: Int32;
  private let m_languages: String;
  private let m_ready: Bool;
  private let m_ticking: Bool;
  // Hubs drawn before the texts were there: marked once they are.
  private let m_pending: array<wref<DialogHubLogicController>>;

  public static func Get() -> ref<JNAService> {
    return GameInstance.GetScriptableServiceContainer().GetService(n"JohnnyAffinity.JNAService") as JNAService;
  }

  private cb func OnLoad() {
    this.m_table = JNATable.Create();
    GameInstance.GetCallbackSystem().RegisterCallback(n"Session/Ready", this, n"OnSessionReady");
  }

  private cb func OnSessionReady(evt: ref<GameSessionEvent>) {
    if evt.IsPreGame() {
      return;
    }
    JNADebug(this.GetSettings(), "v0.1.0, session ready");
    // Callbacks of the session before died with it.
    this.m_ticking = false;
    this.m_token = null;
    ArrayClear(this.m_pending);
    if !this.m_ready || NotEquals(this.m_languages, this.ReadLanguages()) {
      this.StartLoading();
    }
  }

  public func GetSettings() -> ref<JNASettings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = JNASettings.Create();
    }
    return this.m_settings;
  }

  public func GetTable() -> ref<JNATable> {
    return this.m_table;
  }

  // False while the texts are still loading; the hub is then remembered.
  public func EnsureReady(hub: wref<DialogHubLogicController>) -> Bool {
    if this.m_ready && Equals(this.m_languages, this.ReadLanguages()) {
      return true;
    }
    if !ArrayContains(this.m_pending, hub) {
      ArrayPush(this.m_pending, hub);
    }
    if !this.m_ticking {
      this.StartLoading();
    }
    return false;
  }

  private func ReadLanguage(name: CName) -> String {
    let v: ref<ConfigVarListName> = GameInstance.GetSettingsSystem(GetGameInstance()).GetVar(n"/language", name) as ConfigVarListName;
    if !IsDefined(v) {
      return "";
    }
    return NameToString(v.GetValue());
  }

  // Which of the two languages the option list uses is not documented, so both
  // are read ("de-de" or "en-us,de-de").
  private func ReadLanguages() -> String {
    let screen: String = this.ReadLanguage(n"OnScreen");
    let subs: String = this.ReadLanguage(n"Subtitles");
    if Equals(screen, subs) || StrLen(subs) == 0 {
      return screen;
    }
    if StrLen(screen) == 0 {
      return subs;
    }
    return screen + "," + subs;
  }

  private func StartLoading() {
    let first: String;
    let second: String;
    this.m_ready = false;
    this.m_token = null;
    this.m_waits = 0;
    ArrayClear(this.m_jobs);
    this.m_table.ClearTexts();
    this.m_languages = this.ReadLanguages();
    if StrSplitFirst(this.m_languages, ",", first, second) {
      this.AddJobs(first);
      this.AddJobs(second);
    } else {
      this.AddJobs(this.m_languages);
    }
    JNADebug(this.GetSettings(), "loading option texts: language " + this.m_languages + ", "
      + IntToString(ArraySize(this.m_jobs)) + " files");
    if ArraySize(this.m_jobs) == 0 {
      JNALog("no localization files found for language '" + this.m_languages + "'; nothing will be marked");
    }
    this.Schedule();
  }

  private func AddJobs(language: String) {
    let depot: ref<ResourceDepot> = GameInstance.GetResourceDepot();
    let i: Int32 = 0;
    let k: Int32;
    let path: String;
    let job: ref<JNAJob>;
    while i < ArraySize(this.m_table.files) {
      k = 0;
      while k < ArraySize(this.m_table.files[i].paths) {
        path = StrReplace(this.m_table.files[i].paths[k], "*", language);
        if depot.ResourceExists(ResRef.FromName(StringToName(path))) {
          job = new JNAJob();
          job.file = i;
          job.path = path;
          ArrayPush(this.m_jobs, job);
        } else {
          JNADebug(this.GetSettings(), "not installed: " + path);
        }
        k += 1;
      }
      i += 1;
    }
  }

  private func Schedule() {
    this.m_ticking = true;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(new JNATickCallback(), 0.10, false);
  }

  public func OnTick() {
    this.m_ticking = false;
    if this.m_ready {
      return;
    }
    if ArraySize(this.m_jobs) == 0 {
      this.Finish();
      return;
    }
    if !IsDefined(this.m_token) {
      this.m_token = GameInstance.GetResourceDepot().LoadResource(ResRef.FromName(StringToName(this.m_jobs[0].path)));
      this.m_waits = 0;
    }
    if !this.m_token.IsFinished() && this.m_waits < 100 {
      this.m_waits += 1;
      this.Schedule();
      return;
    }
    if this.m_token.IsFinished() {
      this.ReadTexts(this.m_jobs[0], this.m_token.GetResource() as JsonResource);
    } else {
      JNALog("gave up waiting for " + this.m_jobs[0].path);
    }
    this.m_token = null;
    ArrayErase(this.m_jobs, 0);
    this.Schedule();
  }

  private func ReadTexts(job: ref<JNAJob>, res: ref<JsonResource>) {
    let list: ref<localizationPersistenceSubtitleEntries>;
    let entries: array<localizationPersistenceSubtitleEntry>;
    let i: Int32 = 0;
    if IsDefined(res) {
      list = res.root as localizationPersistenceSubtitleEntries;
    }
    if !IsDefined(list) {
      JNALog("unexpected content in " + job.path + "; its options stay unmarked");
      return;
    }
    entries = list.entries;
    while i < ArraySize(entries) {
      this.m_table.SetText(job.file, CRUIDToHash(entries[i].stringId), entries[i].femaleVariant, entries[i].maleVariant);
      i += 1;
    }
    JNADebug(this.GetSettings(), "read " + job.path + ": " + IntToString(ArraySize(entries)) + " entries, option ids found "
      + this.m_table.Coverage(job.file));
  }

  private func Finish() {
    let hubs: array<wref<DialogHubLogicController>> = this.m_pending;
    let i: Int32 = 0;
    this.m_ready = true;
    ArrayClear(this.m_pending);
    JNADebug(this.GetSettings(), "option texts ready");
    while i < ArraySize(hubs) {
      if IsDefined(hubs[i]) {
        hubs[i].JNAMarkChoices();
      }
      i += 1;
    }
  }
}
