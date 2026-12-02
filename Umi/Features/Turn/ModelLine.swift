// What Umi says about a 3D model that builds in the background. The start line is the brain's own, in the user's
// language, like a job's; the ready and failure lines are Umi's own, like a job's "didn't finish" line, so they have a
// fixed Hindi form, with English for any other language.
enum ModelLine {
    static func start(for header: ModelHeader) -> String {
        if let say = header.say {
            return say
        }
        switch JobLanguage(task: header.title) {
        case .english: return "A 3D model takes a little time, I'll say when it is ready."
        case .hindi: return "3D model बनने में थोड़ा समय लगता है, तैयार होते ही बता दूँगा।"
        }
    }

    static func ready(_ build: ModelBuild) -> String {
        switch build.language {
        case .english: "The \(build.title) 3D model is ready."
        case .hindi: "\(build.title) 3D model तैयार है।"
        }
    }

    static func failure(_ build: ModelBuild) -> String {
        switch build.language {
        case .english: "The \(build.title) 3D model could not be made."
        case .hindi: "\(build.title) 3D model नहीं बन पाया।"
        }
    }
}
