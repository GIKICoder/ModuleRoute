//
//  ViewController.swift
//  ModuleRouteExample
//
//  Created by GIKI on 2025/2/14.
//

import UIKit
import ModuleRoute

class ViewController: UIViewController {

    // MARK: - Properties
    private var collectionView: UICollectionView!
    private let cellIdentifier = "Cell"

    private var items: [ItemModel] = [
        ItemModel(title: "Item 1", color: .blue),
        ItemModel(title: "Item 2", color: .green),
        ItemModel(title: "Item 3", color: .orange),
        ItemModel(title: "Item 4", color: .purple)
    ]

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupCollectionView()
    }

    // MARK: - Setup
    private func setupCollectionView() {
        let layout = UICollectionViewFlowLayout()
        layout.itemSize = CGSize(width: (view.frame.width - 40) / 2, height: 100)
        layout.minimumInteritemSpacing = 10
        layout.minimumLineSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)

        collectionView = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
        collectionView.backgroundColor = .white
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.register(CustomCell.self, forCellWithReuseIdentifier: cellIdentifier)
        collectionView.delegate = self
        collectionView.dataSource = self
        view.addSubview(collectionView)
    }
}

// MARK: - UICollectionViewDataSource
extension ViewController: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: cellIdentifier, for: indexPath) as! CustomCell
        cell.configure(with: items[indexPath.item])
        return cell
    }
}

// MARK: - UICollectionViewDelegate
extension ViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let navigator = MRNavigator.default
        if indexPath.item == 1 {
            // 服务调用：resolve 路由获取 VC，自行控制展示方式
            let result = navigator.resolve(DetailRoute())
            if case .navigator(let vc) = result {
                navigationController?.pushViewController(vc, animated: true)
            }
        } else {
            // 普通导航：navigator 自动找 topViewController
            navigator.navigate(to: ChatRoute(), from: self)
        }
    }
}

// MARK: - Custom Cell
class CustomCell: UICollectionViewCell {
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.textColor = .white
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(titleLabel)
        titleLabel.frame = contentView.bounds
        titleLabel.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        layer.cornerRadius = 8
        clipsToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: ItemModel) {
        titleLabel.text = item.title
        contentView.backgroundColor = item.color
    }
}

// MARK: - Model
struct ItemModel {
    let title: String
    let color: UIColor
}
