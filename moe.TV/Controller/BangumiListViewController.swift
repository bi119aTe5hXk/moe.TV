//
//  BangumiListViewController.swift
//  moe.TV
//
//  Created by bi119aTe5hXk on 2023/08/09.
//

import Foundation


class BangumiListViewController: ObservableObject{
    @Published var bgmList = [BangumiItemModel]()
    @Published var isLoading = false
	@Published var isLoadingNextPage = false
    @Published var searchText = ""
	@Published private(set) var submittedSearchKeyword = ""
    @Published var showLogoutAlert = false

    private let settingsHandler = SettingsHandler()
	private let albireoV2PageSize = 24
	private var albireoV2CurrentFunc: FuncViewModel?
	private var albireoV2CurrentSearchKeyword = ""
	private var albireoV2NextOffset = 0
	private var albireoV2CanLoadMore = false
	private var listRequestID = UUID()

    private func updateBGMList(list:[BangumiItemModel]){
        print("setting \(list.count) objects")
        
        DispatchQueue.main.async {
            self.isLoading = false
            self.bgmList = list
        }
    }
    
    
    func getBGMList(funcType:FuncViewModel?, searchKeyword rawKeyword:String){
        if let type = funcType{
			let searchKeyword = type == .search ? rawKeyword.trimmingCharacters(in: .whitespacesAndNewlines) : ""
			let requestID = UUID()
			listRequestID = requestID
			submittedSearchKeyword = searchKeyword
			resetAlbireoV2Pagination(funcType: type, searchKeyword: searchKeyword)
			bgmList = []
			isLoadingNextPage = false
			guard type != .search || !searchKeyword.isEmpty else {
				isLoading = false
				return
			}
			isLoading = true
			settingsHandler.registerSettings()
            isAlbireoLoginValid { result in
				DispatchQueue.main.async {
					guard self.listRequestID == requestID else { return }
	                if result{
						if self.settingsHandler.getAlbireoAuthMode() == .albireoV2OAuth {
							self.getAlbireoV2DebugList(funcType: type, searchKeyword: searchKeyword)
							return
						}
	                    switch type {
	                    case .mybangumi:
	                        print("BangumiListViewModel.getMyBGMList")
	                        getAlbireoMyBangumiList { result, data in
	                            self.resultHandler(result: result, data: data, saveTopShelf: true)
	                        }
	                        return
	                    case .onair:
	                        print("BangumiListViewModel.getOnAirBGMList")
	                        getAlbireoOnAirList { result, data in
	                            self.resultHandler(result: result, data: data, saveTopShelf: false)
	                        }
	                        return
						case .history:
							print("BangumiListViewModel.getHistoryBGMList")
							self.resultHandler(result: true, data: readPlaybackHistory(), saveTopShelf: false)
							return
	                    case .search:
	                        getAlbireoAllBangumiList(page: 1, name: searchKeyword) { result, data in
								DispatchQueue.main.async {
									guard self.listRequestID == requestID else { return }
									self.isLoading = false
									self.bgmList = result ? (data as? [BangumiItemModel] ?? []) : []
								}
	                        }
	                        return
	                    case .allbangumi:
	                        getAlbireoAllBangumiList(page: 1, name: "") { result, data in
	                            self.resultHandler(result: result, data: data, saveTopShelf: false)
	                        }
	                        return
	                    }
	                }else{
	                    print("Albireo login info error. Cookie expired?")
					self.isLoading = false
					self.bgmList = []
					self.showLogoutAlert = true
	                }
				}
            }
            
		}
	}

	func loadNextPageIfNeeded(currentItem: BangumiItemModel?) {
		guard settingsHandler.getAlbireoAuthMode() == .albireoV2OAuth,
			  albireoV2CanLoadMore,
			  isLoading == false,
			  isLoadingNextPage == false,
			  let funcType = albireoV2CurrentFunc,
			  funcType == .allbangumi,
			  let currentItem,
			  bgmList.last?.id == currentItem.id else {
			return
		}

		loadAlbireoV2BangumiPage(funcType: funcType, searchKeyword: albireoV2CurrentSearchKeyword, append: true)
	}

	var nextSearchPageOffset: Int? {
		guard albireoV2CurrentFunc == .search, albireoV2CanLoadMore, !isLoading,
			  !submittedSearchKeyword.isEmpty,
			  searchText.trimmingCharacters(in: .whitespacesAndNewlines) == submittedSearchKeyword else { return nil }
		return albireoV2NextOffset
	}

	func loadNextSearchPage(offset: Int) {
		guard nextSearchPageOffset == offset, !isLoadingNextPage else { return }
		loadAlbireoV2BangumiPage(funcType: .search, searchKeyword: submittedSearchKeyword, append: true)
	}

	private func resetAlbireoV2Pagination(funcType: FuncViewModel, searchKeyword: String) {
		albireoV2CurrentFunc = funcType
		albireoV2CurrentSearchKeyword = searchKeyword
		albireoV2NextOffset = 0
		albireoV2CanLoadMore = false
	}
    
	private func getAlbireoV2DebugList(funcType: FuncViewModel, searchKeyword: String) {
		let requestID = listRequestID
		let completion: (Bool, Any) -> Void = { result, data in
			DispatchQueue.main.async {
				guard self.listRequestID == requestID else {
					print("Ignoring stale Albireo V2 \(funcType) list response")
					return
				}

				guard result else {
					self.isLoading = false
					self.bgmList = []
					print("Albireo V2 list request failed: \(data)")
					return
				}

				guard let list = data as? [BangumiItemModel] else {
					self.isLoading = false
					self.bgmList = []
					print("Albireo V2 list response has unexpected type: \(type(of: data))")
					return
				}

				if let firstItem = list.first {
					print("Albireo V2 decoded list count: \(list.count), first: \(firstItem.id), \(firstItem.name ?? ""), favorite_status: \(String(describing: firstItem.favorite_status)), unwatched: \(firstItem.unwatched_count ?? 0)")
				} else {
					print("Albireo V2 decoded list count: 0")
				}
				self.isLoading = false
				self.bgmList = list
			}
		}

		switch funcType {
		case .mybangumi:
			getAlbireoV2FavoriteList(status: .watching, completion: completion)
		case .onair:
			getAlbireoV2OnAirList(completion: completion)
		case .history:
			self.resultHandler(result: true, data: readPlaybackHistory(), saveTopShelf: false)
		case .search:
			loadAlbireoV2BangumiPage(funcType: funcType, searchKeyword: searchKeyword, append: false)
		case .allbangumi:
			loadAlbireoV2BangumiPage(funcType: funcType, searchKeyword: searchKeyword, append: false)
		}
	}

	private func loadAlbireoV2BangumiPage(funcType: FuncViewModel, searchKeyword: String, append: Bool) {
		let requestID = listRequestID
		if append {
			isLoadingNextPage = true
		} else {
			isLoading = true
		}

		getAlbireoV2BangumiList(
			keyword: searchKeyword,
			offset: append ? albireoV2NextOffset : 0,
			limit: albireoV2PageSize
		) { result, data in
			DispatchQueue.main.async {
				guard self.listRequestID == requestID else { return }
				guard result, let list = data as? [BangumiItemModel] else {
					if funcType == .search {
						self.albireoV2CanLoadMore = false
					}
					self.isLoading = false
					self.isLoadingNextPage = false
					print("Albireo V2 paged bangumi request failed: \(data)")
					return
				}
				if append {
					let existingIDs = Set(self.bgmList.map { $0.id })
					self.bgmList.append(contentsOf: list.filter { existingIDs.contains($0.id) == false })
				} else {
					self.bgmList = list
				}
				self.albireoV2NextOffset = (append ? self.albireoV2NextOffset : 0) + list.count
				self.albireoV2CanLoadMore = list.count >= self.albireoV2PageSize
				self.isLoading = false
				self.isLoadingNextPage = false
				print("Albireo V2 loaded page count: \(list.count), total: \(self.bgmList.count), canLoadMore: \(self.albireoV2CanLoadMore)")
			}
		}
	}

    private func resultHandler(result:Bool, data:Any?, saveTopShelf:Bool){
        if !result{
            print("Albireo login failed, cookie expired")
            DispatchQueue.main.async {
                self.isLoading = false
            }
            return
        }
        if let list = data as? [BangumiItemModel]{
            if list.count <= 0 {
                print("bgmList.count <= 0, ignore")
				DispatchQueue.main.async {
					self.isLoading = false
				}
                return
            }else{
                print("loaded \(list.count) items from bgmList")
                self.updateBGMList(list: list)
                
#if os(tvOS)
                if saveTopShelf{
                    let save = SettingsHandler()
                    save.setTopShelf(array: list)
                }
#endif
            }
        }
    }
    
    func isSearchable(selectedFunc:FuncViewModel?) -> Bool{
        if bgmList.count >= 5{
            return true
        }
        if selectedFunc == .search{
            return true
        }
        return false
    }
    
    func displayedBangumi(for selectedFunc: FuncViewModel?) -> [BangumiItemModel] {
        guard !isLoading else { return [] }
		if selectedFunc == .search {
			let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !keyword.isEmpty, keyword == submittedSearchKeyword else { return [] }
			return titleSearchResults(keyword: keyword)
		}
        guard !searchText.isEmpty else { return bgmList }
        return bgmList.filter {
            ($0.name ?? "").localizedStandardContains(searchText)
                || ($0.name_cn ?? "").localizedStandardContains(searchText)
        }
    }

	private func titleSearchResults(keyword: String) -> [BangumiItemModel] {
		let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
		let query = keyword.folding(options: options, locale: .current)
		guard !query.isEmpty else { return [] }

		var matches = [[BangumiItemModel]](repeating: [], count: 3)
		for item in bgmList {
			let titles = [item.name, item.name_cn].compactMap { $0 }.map {
				$0.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: options, locale: .current)
			}
			if titles.contains(query) {
				matches[0].append(item)
			} else if titles.contains(where: { $0.hasPrefix(query) }) {
				matches[1].append(item)
			} else if titles.contains(where: { $0.contains(query) }) {
				matches[2].append(item)
			}
		}
		return matches.flatMap { $0 }
	}
    
}
