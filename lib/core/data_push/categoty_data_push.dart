import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:sure_wholesaler/core/constants/collections.dart';
import 'package:sure_wholesaler/core/data_push/catalog_seed_data.dart';
import 'package:sure_wholesaler/models/category_model.dart';

class CategoryDataPush {
  final now = DateTime.now();

  int _categoryCount(String categoryDocId) {
    return CatalogSeedData.products.where((p) => p.categoryId == categoryDocId).length;
  }

  int _subcategoryCount(String subCategoryDocId) {
    return CatalogSeedData.products.where((p) => p.subCategoryId == subCategoryDocId).length;
  }

  CategoryModel _sub({
    required String docId,
    required String id,
    required String name,
    required String description,
    required String parentId,
    required String parentName,
    required int sortOrder,
    String imageUrl = '',
  }) =>
      CategoryModel(
        docId: docId,
        id: id,
        name: name,
        description: description,
        status: 'active',
        imageUrl: imageUrl,
        sortOrder: sortOrder,
        productCount: _subcategoryCount(id),
        parentId: parentId,
        parentName: parentName,
        isStoryItem: false,
        createdAt: now,
        updatedAt: now,
        level: 1,
      );
  List<CategoryModel> get categories => [
        /// 1 — ELECTRONICS
        CategoryModel(
          docId: 'cat_electronics',
          id: 'electronics',
          name: 'Electronics',
          description: 'Latest gadgets, devices & accessories',
          status: 'active',
          imageUrl: 'https://images.pexels.com/photos/356056/pexels-photo-356056.jpeg?auto=compress&cs=tinysrgb&w=400',
          sortOrder: 1,
          productCount: _categoryCount('cat_electronics'),
          parentId: null,
          parentName: null,
          isStoryItem: true,
          createdAt: now,
          updatedAt: now,
          level: 0,
          children: [
            _sub(
              docId: 'sub_mobiles',
              id: 'mobiles',
              name: 'Mobiles',
              description: 'Smartphones and accessories',
              parentId: 'cat_electronics',
              parentName: 'Electronics',
              sortOrder: 1,
              imageUrl: 'https://images.pexels.com/photos/788946/pexels-photo-788946.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
            _sub(
              docId: 'sub_laptops',
              id: 'laptops',
              name: 'Laptops',
              description: 'Work and gaming laptops',
              parentId: 'cat_electronics',
              parentName: 'Electronics',
              sortOrder: 2,
              imageUrl: 'https://images.pexels.com/photos/18105/pexels-photo.jpg?auto=compress&cs=tinysrgb&w=300',
            ),
            _sub(
              docId: 'sub_accessories',
              id: 'accessories',
              name: 'Accessories',
              description: 'Chargers, headphones and more',
              parentId: 'cat_electronics',
              parentName: 'Electronics',
              sortOrder: 3,
              imageUrl: 'https://images.pexels.com/photos/3587478/pexels-photo-3587478.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
            _sub(
              docId: 'sub_wearables',
              id: 'wearables',
              name: 'Wearables',
              description: 'Smart watches and wearable tech',
              parentId: 'cat_electronics',
              parentName: 'Electronics',
              sortOrder: 4,
              imageUrl: 'https://images.pexels.com/photos/437037/pexels-photo-437037.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
          ],
        ),

        /// 2 — FASHION
        CategoryModel(
          docId: 'cat_fashion',
          id: 'fashion',
          name: 'Fashion',
          description: 'Trendy clothes, shoes & accessories',
          status: 'active',
          imageUrl: 'https://images.pexels.com/photos/1884581/pexels-photo-1884581.jpeg?auto=compress&cs=tinysrgb&w=400',
          sortOrder: 2,
          productCount: _categoryCount('cat_fashion'),
          parentId: null,
          parentName: null,
          isStoryItem: true,
          createdAt: now,
          updatedAt: now,
          level: 0,
          children: [
            _sub(
              docId: 'sub_men',
              id: 'men',
              name: 'Men',
              description: 'Men clothing and style',
              parentId: 'cat_fashion',
              parentName: 'Fashion',
              sortOrder: 1,
              imageUrl: 'https://images.pexels.com/photos/1043474/pexels-photo-1043474.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
            _sub(
              docId: 'sub_women',
              id: 'women',
              name: 'Women',
              description: 'Women clothing collection',
              parentId: 'cat_fashion',
              parentName: 'Fashion',
              sortOrder: 2,
              imageUrl: 'https://images.pexels.com/photos/1154861/pexels-photo-1154861.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
            _sub(
              docId: 'sub_footwear',
              id: 'footwear',
              name: 'Footwear',
              description: 'Shoes and sports footwear',
              parentId: 'cat_fashion',
              parentName: 'Fashion',
              sortOrder: 3,
              imageUrl: 'https://images.pexels.com/photos/19090/pexels-photo.jpg?auto=compress&cs=tinysrgb&w=300',
            ),
          ],
        ),

        /// 3 — HOME & LIVING
        CategoryModel(
          docId: 'cat_home',
          id: 'home',
          name: 'Home & Living',
          description: 'Furniture and home essentials',
          status: 'active',
          imageUrl: 'https://images.pexels.com/photos/1571460/pexels-photo-1571460.jpeg?auto=compress&cs=tinysrgb&w=400',
          sortOrder: 3,
          productCount: _categoryCount('cat_home'),
          parentId: null,
          parentName: null,
          isStoryItem: true,
          createdAt: now,
          updatedAt: now,
          level: 0,
          children: [
            _sub(
              docId: 'sub_furniture',
              id: 'furniture',
              name: 'Furniture',
              description: 'Sofas, tables and chairs',
              parentId: 'cat_home',
              parentName: 'Home & Living',
              sortOrder: 1,
              imageUrl: 'https://images.pexels.com/photos/1866149/pexels-photo-1866149.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
            _sub(
              docId: 'sub_decor',
              id: 'decor',
              name: 'Decor',
              description: 'Home decoration items',
              parentId: 'cat_home',
              parentName: 'Home & Living',
              sortOrder: 2,
              imageUrl: 'https://images.pexels.com/photos/1090638/pexels-photo-1090638.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
          ],
        ),

        /// 4 — BEAUTY
        CategoryModel(
          docId: 'cat_beauty',
          id: 'beauty',
          name: 'Beauty',
          description: 'Cosmetics and personal care',
          status: 'active',
          imageUrl: 'https://images.pexels.com/photos/3373739/pexels-photo-3373739.jpeg?auto=compress&cs=tinysrgb&w=400',
          sortOrder: 4,
          productCount: _categoryCount('cat_beauty'),
          parentId: null,
          parentName: null,
          isStoryItem: true,
          createdAt: now,
          updatedAt: now,
          level: 0,
          children: [
            _sub(
              docId: 'sub_skincare',
              id: 'skincare',
              name: 'Skincare',
              description: 'Daily skincare and personal care',
              parentId: 'cat_beauty',
              parentName: 'Beauty',
              sortOrder: 1,
              imageUrl: 'https://images.pexels.com/photos/3616956/pexels-photo-3616956.jpeg?auto=compress&cs=tinysrgb&w=300',
            ),
          ],
        ),

        /// 5 — DAIRY
        CategoryModel(
          docId: 'cat_dairy',
          id: 'dairy',
          name: 'Dairy',
          description: 'Fresh milk, cheese, butter and eggs',
          status: 'active',
          imageUrl: 'https://images.unsplash.com/photo-1628088062854-d1870b4553da?q=80&w=600',
          sortOrder: 5,
          productCount: _categoryCount('cat_dairy'),
          parentId: null,
          parentName: null,
          isStoryItem: true,
          createdAt: now,
          updatedAt: now,
          level: 0,
          children: [
            _sub(
              docId: 'sub_milk',
              id: 'milk',
              name: 'Milk',
              description: 'Fresh and organic milk',
              parentId: 'cat_dairy',
              parentName: 'Dairy',
              sortOrder: 1,
              imageUrl:
                  'https://as1.ftcdn.net/jpg/18/80/59/42/1000_F_1880594218_XjaqI69EekKCqJy2UN5GMVeqo0QGSvFp.jpg'
            ),
            _sub(
              docId: 'sub_cheese',
              id: 'cheese',
              name: 'Cheese',
              description: 'Various types of gourmet cheese',
              parentId: 'cat_dairy',
              parentName: 'Dairy',
              sortOrder: 2,
              imageUrl:
                  'https://encrypted-tbn0.gstatic.com/shopping?q=tbn:ANd9GcSPfR3YUf8PAkNmx9U9fVWpcF9B5VKoJOhAcPiRcP2Xnk7KKjuWNtBbcpePM9IH09_ZiVj-RC53ePrHTM1kbDCq6bp2H29Qug',
            ),
            _sub(
                docId: 'sub_butter',
                id: 'butter',
                name: 'Butter & Ghee',
                description: 'Pure butter and organic ghee',
                parentId: 'cat_dairy',
                parentName: 'Dairy',
                sortOrder: 3,
                imageUrl:
                    'https://media.istockphoto.com/id/1339866458/photo/homemade-ghee-in-container-on-a-table.jpg?s=2048x2048&w=is&k=20&c=DXpiSvrKzFrNtq0qYZAK6kG8xkOOQ_kgYhSqSC2yATc='),
          ],
        ),
      ];

  Future<void> pushCategories() async {
    final firestore = FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store');
    final batch = firestore.batch();

    await clearCategories();
    debugPrint('Pushing categories...');

    for (final category in categories) {
      if (category.docId.isEmpty) continue;

      final docRef = firestore.collection(Collections.categories).doc(category.docId);
      batch.set(docRef, {
        ...category.toFirestore(),
        'createdAt': Timestamp.fromDate(category.createdAt ?? now),
        'updatedAt': Timestamp.fromDate(category.updatedAt ?? now),
      });

      if (category.children != null) {
        for (final child in category.children!) {
          if (child.docId.isEmpty) continue;

          final childRef = firestore.collection(Collections.categories).doc(child.docId);
          batch.set(childRef, {
            ...child.toFirestore(),
            'createdAt': Timestamp.fromDate(child.createdAt ?? now),
            'updatedAt': Timestamp.fromDate(child.updatedAt ?? now),
          });
        }
      }
    }

    await batch.commit();
    debugPrint('Categories pushed successfully');
  }

  Future<void> clearCategories() async {
    final firestore = FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: 'vkart-store');
    final snap = await firestore.collection(Collections.categories).get();

    const chunkSize = 400;
    for (var i = 0; i < snap.docs.length; i += chunkSize) {
      final batch = firestore.batch();
      final end = (i + chunkSize > snap.docs.length) ? snap.docs.length : i + chunkSize;
      for (final doc in snap.docs.sublist(i, end)) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
    debugPrint('Categories cleared');
  }
}
