import Foundation

@main
struct CareerSmoke {
    static func main() {
        // Never read or change the active save, including when run from the app.
        let name = "apex.driver.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName:name)!
        defer {defaults.removePersistentDomain(forName:name)}
        func session() -> DriverCareer { DriverCareer(defaults:defaults) }
        func totals() -> [String:Any] {
            let data = defaults.data(forKey:"driverCareer.v1")!
            return try! JSONSerialization.jsonObject(with:data) as! [String:Any]
        }
        let points = [25,18,15,12,10,8,6,4,2,1]+Array(repeating:0,count:Grid.count-10)
        let places = Array(1...Grid.count)
        precondition(session().sign(-1) == nil && session().sign(1) == nil)
        precondition(session().sign(2) == nil && session().sign(11) == nil)
        let first = session().sign(0)!
        let saved = defaults.data(forKey:"driverCareer.v1")
        session().record(first,place:1,points:[])
        precondition(saved == defaults.data(forKey:"driverCareer.v1"))
        for season in 0...2 {
            for i in 0...2 {
                let entry = session().sign(season)!
                precondition(entry.roundIndex == i)
                precondition(entry.points == points.map {$0*i})
                precondition(entry.livery == [8,2,0][season])
                precondition((0...3).contains(entry.weather))
                if i == 2 && season == 0 {
                    // Endorsement threshold reached but still signed to Williams.
                    precondition(session().sign(1) == nil)
                }
                let updated = points.map {$0*(i+1)}
                session().record(entry,place:1,points:updated,places:places)
                let before = defaults.data(forKey:"driverCareer.v1")
                session().record(entry,place:1,points:updated,places:places)
                session().record(first,place:1,points:points,places:places)
                precondition(before == defaults.data(forKey:"driverCareer.v1"))
            }
            let s = totals()
            precondition(s["season"] as? Int == season+1)
            precondition(s["titles"] as? Int == season+1)
            precondition(s["wins"] as? Int == (season+1)*3)
            precondition(s["credits"] as? Int == [14750,35500,68250][season])
        }
        let fullSave=defaults.data(forKey:"driverCareer.v1")!
        var teams=Set<String>()
        for contract in 0..<11 {
            defaults.set(fullSave,forKey:"driverCareer.v1")
            teams.insert(Grid.entries[session().sign(contract)!.livery].team)
        }
        precondition(teams.count==11)
        defaults.set(fullSave,forKey:"driverCareer.v1")
        let entry = session().sign(1)!
        var final = points
        final.swapAt(0,1)
        let mut = session()
        mut.record(entry,place:2,points:final)
        precondition(totals()["position"] as? Int == 2)
        var legacy=totals()
        legacy["points"]=Array(final.prefix(10))
        defaults.set(try! JSONSerialization.data(withJSONObject:legacy),forKey:"driverCareer.v1")
        let imported=session().sign(1)!
        precondition(imported.roundIndex==1 && imported.points==final)
        session().record(imported,place:22,points:final,places:Array(places.reversed()))
        precondition((totals()["points"] as? [Int])?.count==Grid.count && session().sign(1)!.roundIndex==2)
        print("Passed all 11 contracts, legacy 10-car import and P22 classification")
        defaults.set(Data("broken".utf8),forKey:"driverCareer.v1")
        precondition(session().sign(1) == nil)
        precondition(session().sign(0)?.roundIndex == 0)
        print("Passed three career seasons, unlocks, payouts, autosave, duplicate and invalid result checks")
    }
}
